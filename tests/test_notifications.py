"""
Push notification tests with a mocked Firebase client. No network or Firebase project is used,
so these prove the app attempts pushes correctly, not that a phone receives them.
"""

import os
import sys
import uuid
from types import SimpleNamespace

import mysql.connector
import pytest
from dotenv import load_dotenv
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend")))

from app.config import settings
from app.db import get_mongodb_database, NOTIFICATION_LOG
from app.main import app
from app.services import notifier as notifier_module
from app.services.notifier import (
    FirebaseNotifier, LogNotifier, Notifier, PushResult, dispatch_pending_escalations,
    get_notifier, notify, set_notifier, wait_for_pushes,
)

load_dotenv(os.path.join(os.path.dirname(__file__), "..", ".env"))

client = TestClient(app)


class RecordingNotifier(Notifier):
    """Stands in for Firebase: records every push it is asked to send."""

    name = "recording"

    def __init__(self, fail=False):
        self.calls = []
        self.fail = fail

    def push(self, tokens, title, message, data):
        self.calls.append(SimpleNamespace(tokens=list(tokens), title=title, message=message, data=data))
        if self.fail:
            raise RuntimeError("FCM unavailable")
        return PushResult(sent=len(tokens))


@pytest.fixture()
def recorder():
    fake = RecordingNotifier()
    set_notifier(fake)
    yield fake
    wait_for_pushes()
    set_notifier(None)


@pytest.fixture()
def root_db():
    conn = mysql.connector.connect(
        host=os.environ.get("MYSQL_HOST", "localhost"),
        user="root",
        password=os.environ.get("MYSQL_ROOT_PASSWORD", ""),
        database=os.environ.get("MYSQL_DATABASE", "campus_complaint_db"),
        autocommit=True,
    )
    cursor = conn.cursor(dictionary=True)
    yield cursor
    cursor.execute("DELETE FROM device_token WHERE token LIKE 'test-token-%'")
    cursor.close()
    conn.close()


def login(email):
    res = client.post("/auth/login", json={"email": email, "password": "password123"})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}, res.json()["user"]["user_id"]


@pytest.fixture(scope="module")
def users():
    return {
        "student": login("rahul.k@rvce.edu.in"),
        "student2": login("sneha.a@rvce.edu.in"),
        "staff": login("ramesh.m@rvce.edu.in"),
        "authority": login("hod.cse@rvce.edu.in"),
    }


def register_token(headers, token=None):
    token = token or f"test-token-{uuid.uuid4().hex}"
    res = client.post("/auth/device-token", json={"token": token, "platform": "android"}, headers=headers)
    assert res.status_code == 200, res.text
    return token


def new_complaint(users, root_db, priority="low"):
    root_db.execute("SELECT room_id FROM room WHERE type = 'classroom' ORDER BY room_id LIMIT 1")
    res = client.post("/complaints", json={
        "room_id": root_db.fetchone()["room_id"], "category": "electrical",
        "description": "Push notification test complaint", "priority": priority,
    }, headers=users["student"][0])
    assert res.status_code == 201, res.text
    return res.json()["complaint_id"]


def assign(users, cid):
    res = client.post(f"/complaints/{cid}/assign", json={"staff_id": users["staff"][1], "remarks": "go"},
                      headers=users["authority"][0])
    assert res.status_code == 200, res.text


def status_of(root_db, cid):
    root_db.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    return root_db.fetchone()["status"]


# --- Push is attempted at each event ---

def test_push_on_assignment(users, root_db, recorder):
    staff_token = register_token(users["staff"][0])
    student_token = register_token(users["student"][0])
    cid = new_complaint(users, root_db)

    assign(users, cid)
    wait_for_pushes()

    assigned = [c for c in recorder.calls if c.data["complaint_id"] == str(cid)]
    assert any(staff_token in c.tokens and c.title == "Complaint Assigned" for c in assigned)
    assert any(student_token in c.tokens for c in assigned)
    assert all(c.data["type"] == "assignment" for c in assigned)


def test_push_on_status_change(users, root_db, recorder):
    student_token = register_token(users["student"][0])
    cid = new_complaint(users, root_db)
    assign(users, cid)
    wait_for_pushes()
    recorder.calls.clear()

    res = client.patch(f"/complaints/{cid}/status", json={"status": "in_progress"}, headers=users["staff"][0])
    assert res.status_code == 200
    wait_for_pushes()

    assert any(student_token in c.tokens and "in_progress" in c.message and c.data["type"] == "status_change"
               for c in recorder.calls)


def test_push_on_feedback_goes_to_staff(users, root_db, recorder):
    staff_token = register_token(users["staff"][0])
    cid = new_complaint(users, root_db)
    assign(users, cid)
    for status in ("in_progress", "resolved"):
        client.patch(f"/complaints/{cid}/status", json={"status": status}, headers=users["staff"][0])
    wait_for_pushes()
    recorder.calls.clear()

    res = client.post(f"/complaints/{cid}/feedback", json={"rating": 5, "accept": True}, headers=users["student"][0])
    assert res.status_code == 200
    wait_for_pushes()

    assert any(staff_token in c.tokens and c.data["type"] == "feedback" for c in recorder.calls)


def test_push_on_escalation_goes_to_building_authority(users, root_db, recorder):
    authority_token = register_token(users["authority"][0])
    cid = new_complaint(users, root_db, priority="high")
    root_db.execute("UPDATE complaint SET created_at = NOW() - INTERVAL 72 HOUR WHERE complaint_id = %s", (cid,))

    res = client.post("/analytics/run-escalation-check", headers=users["authority"][0])
    assert res.status_code == 200
    assert res.json()["escalated_count"] >= 1
    wait_for_pushes()

    pushes = [c for c in recorder.calls if c.data["complaint_id"] == str(cid)]
    assert len(pushes) == 1
    assert authority_token in pushes[0].tokens
    assert pushes[0].data["type"] == "escalation"


def test_escalation_from_the_mysql_event_is_notified_once(users, root_db, recorder):
    """The event runs inside MySQL. Simulate it with a direct CALL, then run the API's poller."""
    register_token(users["authority"][0])
    cid = new_complaint(users, root_db, priority="high")
    root_db.execute("UPDATE complaint SET created_at = NOW() - INTERVAL 72 HOUR WHERE complaint_id = %s", (cid,))
    root_db.execute("CALL run_escalation_check()")

    assert dispatch_pending_escalations() >= 1
    wait_for_pushes()
    assert len([c for c in recorder.calls if c.data["complaint_id"] == str(cid)]) == 1

    # A later poll must not notify the same escalation again
    assert dispatch_pending_escalations() == 0
    wait_for_pushes()
    assert len([c for c in recorder.calls if c.data["complaint_id"] == str(cid)]) == 1


# --- Failures never reach the main transaction ---

def test_push_failure_does_not_break_assignment_or_status(users, root_db):
    set_notifier(RecordingNotifier(fail=True))
    try:
        register_token(users["staff"][0])
        cid = new_complaint(users, root_db)
        assign(users, cid)
        res = client.patch(f"/complaints/{cid}/status", json={"status": "in_progress"}, headers=users["staff"][0])
        assert res.status_code == 200
        wait_for_pushes()
        assert status_of(root_db, cid) == "in_progress"
    finally:
        set_notifier(None)


def test_push_failure_does_not_break_escalation(users, root_db):
    set_notifier(RecordingNotifier(fail=True))
    try:
        cid = new_complaint(users, root_db, priority="high")
        root_db.execute("UPDATE complaint SET created_at = NOW() - INTERVAL 72 HOUR WHERE complaint_id = %s", (cid,))
        res = client.post("/analytics/run-escalation-check", headers=users["authority"][0])
        assert res.status_code == 200
        wait_for_pushes()
        root_db.execute("SELECT escalation_level FROM complaint WHERE complaint_id = %s", (cid,))
        assert root_db.fetchone()["escalation_level"] == 1
    finally:
        set_notifier(None)


def test_token_lookup_failure_is_contained(users, root_db, recorder, monkeypatch):
    def broken(_user_id):
        raise RuntimeError("database unavailable")

    monkeypatch.setattr(notifier_module, "_device_tokens", broken)
    cid = new_complaint(users, root_db)
    assign(users, cid)
    wait_for_pushes()
    assert status_of(root_db, cid) == "assigned"
    assert recorder.calls == []


def test_notify_never_raises_even_if_everything_is_down(monkeypatch):
    def boom(*args, **kwargs):
        raise RuntimeError("down")

    monkeypatch.setattr(notifier_module.mongo_logging, "log_notification", boom)
    notify(1, 1, "title", "message")  # must not raise


def test_mongo_down_still_attempts_push_and_skips_escalation_dispatch(users, root_db, recorder, monkeypatch):
    token = register_token(users["staff"][0])
    monkeypatch.setattr("app.services.mongo_logging.get_mongodb_database", lambda: None)
    monkeypatch.setattr(notifier_module, "get_mongodb_database", lambda: None)

    notify(users["staff"][1], None, "Title", "Message")
    wait_for_pushes()
    assert any(token in c.tokens for c in recorder.calls)
    assert dispatch_pending_escalations() == 0


# --- In-app log and delivery state ---

def test_in_app_notification_records_delivery_state(users, root_db, recorder):
    token = register_token(users["staff"][0])
    title = f"Delivery test {uuid.uuid4().hex}"
    notify(users["staff"][1], None, title, "Message")
    wait_for_pushes()

    assert any(token in c.tokens for c in recorder.calls)
    doc = get_mongodb_database()[NOTIFICATION_LOG].find_one({"title": title})
    assert doc["delivery"] == "sent"


def test_default_notifier_sends_nothing_and_stays_in_app(users, monkeypatch):
    monkeypatch.setattr(settings, "FIREBASE_CREDENTIALS_PATH", None)
    set_notifier(None)
    assert isinstance(get_notifier(), LogNotifier)
    assert client.get("/health").json()["push"] == "log"

    title = f"In-app test {uuid.uuid4().hex}"
    notify(users["staff"][1], None, title, "Message")
    wait_for_pushes()
    assert get_mongodb_database()[NOTIFICATION_LOG].find_one({"title": title})["delivery"] == "in_app_only"
    set_notifier(None)


def test_bad_credentials_fall_back_to_in_app_only(monkeypatch):
    monkeypatch.setattr(settings, "FIREBASE_CREDENTIALS_PATH", "C:/does/not/exist.json")
    set_notifier(None)
    try:
        assert isinstance(get_notifier(), LogNotifier)
    finally:
        set_notifier(None)


# --- FirebaseNotifier against a mocked firebase_admin client ---

@pytest.fixture()
def mocked_fcm(monkeypatch):
    from firebase_admin import messaging

    sent = []

    def fake_send(message, app=None):
        sent.append((message, app))
        return SimpleNamespace(
            success_count=1,
            failure_count=2,
            responses=[
                SimpleNamespace(success=True, exception=None),
                SimpleNamespace(success=False, exception=messaging.UnregisteredError("gone")),
                SimpleNamespace(success=False, exception=RuntimeError("temporary")),
            ],
        )

    monkeypatch.setattr(messaging, "send_each_for_multicast", fake_send)
    return sent


def test_firebase_notifier_builds_message_and_reports_dead_tokens(mocked_fcm):
    fake_app = object()
    notifier = FirebaseNotifier(app=fake_app)

    result = notifier.push(["good", "dead", "flaky"], "Title", "Body", {"complaint_id": "7", "type": "assignment"})

    message, used_app = mocked_fcm[0]
    assert used_app is fake_app
    assert message.tokens == ["good", "dead", "flaky"]
    assert (message.notification.title, message.notification.body) == ("Title", "Body")
    assert message.data == {"complaint_id": "7", "type": "assignment"}
    assert message.android.priority == "high"
    assert (result.sent, result.failed) == (1, 2)
    assert result.invalid_tokens == ["dead"]  # a temporary failure must not delete a token


def test_firebase_notifier_skips_when_user_has_no_devices(mocked_fcm):
    assert FirebaseNotifier(app=object()).push([], "T", "B", {}).sent == 0
    assert mocked_fcm == []


def test_dead_tokens_are_deleted_from_device_token(users, root_db, mocked_fcm):
    token = register_token(users["staff"][0])
    set_notifier(FirebaseNotifier(app=object()))
    try:
        # The mock reports the second token dead, so give this user exactly three tokens
        root_db.execute("DELETE FROM device_token WHERE user_id = %s", (users["staff"][1],))
        tokens = [f"test-token-a-{uuid.uuid4().hex}", f"test-token-b-{uuid.uuid4().hex}", f"test-token-c-{uuid.uuid4().hex}"]
        for t in tokens:
            register_token(users["staff"][0], t)

        notify(users["staff"][1], None, "Title", "Message")
        wait_for_pushes()

        root_db.execute("SELECT token FROM device_token WHERE user_id = %s", (users["staff"][1],))
        remaining = {row["token"] for row in root_db.fetchall()}
        assert len(remaining) == 2  # exactly one was reported UNREGISTERED
    finally:
        set_notifier(None)


# --- Device token endpoints ---

def test_device_token_moves_to_the_account_now_using_the_device(users, root_db):
    token = register_token(users["student"][0])
    register_token(users["student2"][0], token)
    root_db.execute("SELECT user_id FROM device_token WHERE token = %s", (token,))
    assert [row["user_id"] for row in root_db.fetchall()] == [users["student2"][1]]


def test_device_token_registration_is_idempotent_and_requires_login(users, root_db):
    token = register_token(users["student"][0])
    register_token(users["student"][0], token)
    root_db.execute("SELECT COUNT(*) AS n FROM device_token WHERE token = %s", (token,))
    assert root_db.fetchone()["n"] == 1

    body = {"token": token, "platform": "android"}
    assert client.post("/auth/device-token", json=body).status_code in (401, 403)
    assert client.post("/auth/device-token", json={"token": token, "platform": "symbian"},
                       headers=users["student"][0]).status_code == 422


def test_logout_removes_only_own_token(users, root_db):
    token = register_token(users["student"][0])

    res = client.request("DELETE", "/auth/device-token", json={"token": token}, headers=users["student2"][0])
    assert res.status_code == 200
    root_db.execute("SELECT COUNT(*) AS n FROM device_token WHERE token = %s", (token,))
    assert root_db.fetchone()["n"] == 1  # another user's token is untouched

    client.request("DELETE", "/auth/device-token", json={"token": token}, headers=users["student"][0])
    root_db.execute("SELECT COUNT(*) AS n FROM device_token WHERE token = %s", (token,))
    assert root_db.fetchone()["n"] == 0
