"""
Notification delivery.

notify() is the single entry point used by the routers. It always records the notification in
MongoDB (the in-app list) and then attempts a push through the active Notifier:

  FirebaseNotifier  real FCM push, used only when FIREBASE_CREDENTIALS_PATH is set
  LogNotifier       default: no push is sent, the in-app list is the only channel

notify() runs after the database transaction has been committed and never raises, so a push
failure cannot affect the complaint. The push runs on a background thread so a slow FCM call
cannot delay the API response.
"""

from abc import ABC, abstractmethod
from concurrent.futures import ThreadPoolExecutor, wait
from dataclasses import dataclass, field
import logging
import threading
from typing import Dict, List, Optional

from app.config import settings
from app.db import get_mysql_connection, get_mongodb_database, NOTIFICATION_LOG
from app.services import mongo_logging

logger = logging.getLogger(__name__)


@dataclass
class PushResult:
    sent: int = 0
    failed: int = 0
    invalid_tokens: List[str] = field(default_factory=list)


class Notifier(ABC):
    """Strategy for delivering a push notification to a set of device tokens."""

    name = "base"

    @abstractmethod
    def push(self, tokens: List[str], title: str, message: str, data: Dict[str, str]) -> PushResult:
        ...


class LogNotifier(Notifier):
    """Default when Firebase is not configured: records that no push was sent."""

    name = "log"

    def push(self, tokens: List[str], title: str, message: str, data: Dict[str, str]) -> PushResult:
        logger.info(f"[LogNotifier] push skipped ({len(tokens)} device token(s)): {title}")
        return PushResult()


class FirebaseNotifier(Notifier):
    """Sends pushes through Firebase Cloud Messaging."""

    name = "firebase"

    def __init__(self, credentials_path: Optional[str] = None, app=None):
        # Imported here so the API runs without firebase-admin when FCM is not used
        import firebase_admin
        from firebase_admin import credentials, messaging

        self._messaging = messaging
        self._app = app or firebase_admin.initialize_app(
            credentials.Certificate(credentials_path),
            options={"httpTimeout": 10},
            name="campus-fcm",
        )

    def push(self, tokens: List[str], title: str, message: str, data: Dict[str, str]) -> PushResult:
        if not tokens:
            return PushResult()

        batch = self._messaging.send_each_for_multicast(
            self._messaging.MulticastMessage(
                tokens=tokens,
                notification=self._messaging.Notification(title=title, body=message),
                data=data,
                android=self._messaging.AndroidConfig(priority="high"),
            ),
            app=self._app,
        )

        invalid = [
            token for token, response in zip(tokens, batch.responses)
            if not response.success and isinstance(
                response.exception,
                (self._messaging.UnregisteredError, self._messaging.SenderIdMismatchError),
            )
        ]
        return PushResult(sent=batch.success_count, failed=batch.failure_count, invalid_tokens=invalid)


_notifier: Optional[Notifier] = None
_notifier_lock = threading.Lock()
_executor = ThreadPoolExecutor(max_workers=2, thread_name_prefix="push")
_pending = set()
_pending_lock = threading.Lock()
_escalation_lock = threading.Lock()


def get_notifier() -> Notifier:
    """FirebaseNotifier if configured and usable, otherwise LogNotifier."""
    global _notifier
    with _notifier_lock:
        if _notifier is None:
            _notifier = LogNotifier()
            if settings.FIREBASE_CREDENTIALS_PATH:
                try:
                    _notifier = FirebaseNotifier(settings.FIREBASE_CREDENTIALS_PATH)
                    logger.info("Push notifications: Firebase Cloud Messaging enabled")
                except Exception as e:
                    logger.error(f"Firebase setup failed, using in-app notifications only: {e}")
        return _notifier


def set_notifier(notifier: Optional[Notifier]) -> None:
    """Replace the active notifier (tests). None means choose again from settings."""
    global _notifier
    with _notifier_lock:
        _notifier = notifier


def wait_for_pushes(timeout: float = 10) -> None:
    """Block until queued pushes finish (tests)."""
    with _pending_lock:
        pending = set(_pending)
    wait(pending, timeout=timeout)


def _device_tokens(user_id: int) -> List[str]:
    conn = get_mysql_connection()
    try:
        cursor = conn.cursor()
        cursor.execute("SELECT token FROM device_token WHERE user_id = %s", (user_id,))
        tokens = [row[0] for row in cursor.fetchall()]
        cursor.close()
        return tokens
    finally:
        conn.close()


def _remove_tokens(tokens: List[str]) -> None:
    """FCM reported these tokens dead (app uninstalled, etc.); stop sending to them."""
    conn = get_mysql_connection()
    try:
        cursor = conn.cursor()
        cursor.executemany("DELETE FROM device_token WHERE token = %s", [(t,) for t in tokens])
        conn.commit()
        cursor.close()
    finally:
        conn.close()


def _record_delivery(notification_id, delivery: str) -> None:
    db = get_mongodb_database()
    if db is not None and notification_id is not None:
        db[NOTIFICATION_LOG].update_one({"_id": notification_id}, {"$set": {"delivery": delivery}})


def _deliver_push(notification_id, user_id: int, complaint_id: Optional[int], title: str,
                  message: str, notif_type: str) -> None:
    delivery = "failed"
    try:
        notifier = get_notifier()
        if isinstance(notifier, LogNotifier):
            delivery = "in_app_only"
        tokens = _device_tokens(user_id)
        data = {"complaint_id": str(complaint_id or ""), "type": notif_type}
        result = notifier.push(tokens, title, message, data)
        if result.invalid_tokens:
            _remove_tokens(result.invalid_tokens)
        if result.sent:
            delivery = "sent"
        elif not tokens and delivery == "failed":
            delivery = "no_device"
    except Exception as e:
        logger.warning(f"Push to user {user_id} failed: {e}")
    try:
        _record_delivery(notification_id, delivery)
    except Exception as e:
        logger.warning(f"Could not record push delivery: {e}")


def notify(user_id: int, complaint_id: Optional[int], title: str, message: str,
           notif_type: str = "general", **extra) -> None:
    """Record an in-app notification and attempt a push. Never raises."""
    try:
        notification_id = mongo_logging.log_notification(
            user_id, complaint_id, title, message, notif_type, **extra
        )
        future = _executor.submit(
            _deliver_push, notification_id, user_id, complaint_id, title, message, notif_type
        )
        with _pending_lock:
            _pending.add(future)

        def _done(f):
            with _pending_lock:
                _pending.discard(f)

        future.add_done_callback(_done)
    except Exception as e:
        logger.warning(f"Notification for user {user_id} failed: {e}")


def dispatch_pending_escalations() -> int:
    """
    Notify authorities about recent escalation_log rows that have not been notified yet.

    Escalations are created inside MySQL by evt_escalation_check, which cannot call FCM. The API
    polls for them (see lifespan in main.py) and on POST /analytics/run-escalation-check.
    notification_log remembers which escalation_id values were handled, so nothing is sent twice.
    Without MongoDB there is no such record, so this waits until MongoDB is back.

    Returns the number of notifications created.
    """
    db = get_mongodb_database()
    if db is None:
        return 0

    with _escalation_lock:
        conn = get_mysql_connection()
        try:
            cursor = conn.cursor(dictionary=True)
            cursor.execute(
                """SELECT el.escalation_id, el.complaint_id, el.level, el.escalated_to, c.description
                   FROM escalation_log el
                   JOIN complaint c ON el.complaint_id = c.complaint_id
                   WHERE el.escalated_at >= NOW() - INTERVAL 1 DAY"""
            )
            recent = cursor.fetchall()
            cursor.close()
        finally:
            conn.close()

        if not recent:
            return 0

        done = set(db[NOTIFICATION_LOG].distinct(
            "escalation_id",
            {"escalation_id": {"$in": [row["escalation_id"] for row in recent]}},
        ))

        created = 0
        for row in recent:
            if row["escalation_id"] in done:
                continue
            notify(
                user_id=row["escalated_to"],
                complaint_id=row["complaint_id"],
                title=f"Complaint Escalated (Level {row['level']})",
                message=f"Complaint #{row['complaint_id']} has been escalated due to SLA breach: "
                        f"{row['description'][:60]}...",
                notif_type="escalation",
                escalation_id=row["escalation_id"],
            )
            created += 1
        return created
