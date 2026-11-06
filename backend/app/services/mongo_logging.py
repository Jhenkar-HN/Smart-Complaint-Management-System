"""
MongoDB logging and notification services.
All logging operations are designed to be non-fatal if MongoDB is unavailable.
"""

import logging
from datetime import datetime, timezone
from typing import Optional, Dict, Any, List
from app.db import (
    get_mongodb_database,
    ACTIVITY_LOGS,
    ATTACHMENT_METADATA,
    NOTIFICATION_LOG,
    NLP_RESULTS
)

logger = logging.getLogger(__name__)


def log_activity(
    user_id: Optional[int],
    action: str,
    entity: Optional[str] = None,
    entity_id: Optional[int] = None,
    details: Optional[Dict[str, Any]] = None
) -> bool:
    """
    Log an activity event to MongoDB activity_logs collection.
    Non-fatal if MongoDB is down or fails.
    """
    try:
        db = get_mongodb_database()
        if db is not None:
            doc = {
                "user_id": user_id,
                "action": action,
                "entity": entity,
                "entity_id": entity_id,
                "details": details or {},
                "ts": datetime.now(timezone.utc)
            }
            db[ACTIVITY_LOGS].insert_one(doc)
            return True
    except Exception as e:
        logger.warning(f"Failed to write to MongoDB {ACTIVITY_LOGS}: {e}")
    return False


def log_notification(
    user_id: int,
    complaint_id: Optional[int],
    title: str,
    message: str,
    notif_type: str = "general",
    **extra: Any
) -> Optional[Any]:
    """
    Log a notification to MongoDB notification_log collection.
    Non-fatal if MongoDB is down or fails.

    Returns the new document's id, or None if it could not be written.
    """
    try:
        db = get_mongodb_database()
        if db is not None:
            doc = {
                "user_id": user_id,
                "complaint_id": complaint_id,
                "title": title,
                "message": message,
                "type": notif_type,
                "read": False,
                "ts": datetime.now(timezone.utc),
                **extra
            }
            return db[NOTIFICATION_LOG].insert_one(doc).inserted_id
    except Exception as e:
        logger.warning(f"Failed to write to MongoDB {NOTIFICATION_LOG}: {e}")
    return None


def log_nlp_result(
    user_id: Optional[int],
    text: str,
    result: Dict[str, Any],
    complaint_id: Optional[int] = None
) -> bool:
    """
    Log NLP prediction and suggestion results to MongoDB nlp_results collection.
    Non-fatal if MongoDB is down or fails.
    """
    try:
        db = get_mongodb_database()
        if db is not None:
            doc = {
                "user_id": user_id,
                "complaint_id": complaint_id,
                "text": text,
                "predicted_category": result.get("predicted_category"),
                "confidence": result.get("confidence"),
                "suggested_priority": result.get("suggested_priority"),
                "detected_room": result.get("detected_room"),
                "detected_asset": result.get("detected_asset"),
                "ts": datetime.now(timezone.utc)
            }
            db[NLP_RESULTS].insert_one(doc)
            return True
    except Exception as e:
        logger.warning(f"Failed to write to MongoDB {NLP_RESULTS}: {e}")
    return False

