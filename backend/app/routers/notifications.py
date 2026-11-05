"""
Notifications router: fetch user notifications and mark them as read
Backed by MongoDB notification_log collection.
"""

from fastapi import APIRouter, HTTPException, Depends, status
from typing import List, Optional
from datetime import datetime
from pydantic import BaseModel
from bson import ObjectId
import logging

from app.deps import get_current_active_user
from app.db import get_mongodb_database, NOTIFICATION_LOG

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/notifications", tags=["Notifications"])


class NotificationItem(BaseModel):
    id: str
    user_id: int
    complaint_id: Optional[int] = None
    title: str
    message: str
    type: str = "general"
    read: bool = False
    ts: Optional[datetime] = None


class NotificationUpdate(BaseModel):
    read: bool = True


@router.get("", response_model=List[NotificationItem])
def get_user_notifications(current_user: dict = Depends(get_current_active_user)):
    """Get all notifications for the currently logged in user"""
    db = get_mongodb_database()
    if db is None:
        logger.warning("MongoDB not available when fetching notifications")
        return []

    try:
        user_id = current_user["user_id"]
        cursor = db[NOTIFICATION_LOG].find({"user_id": user_id}).sort("ts", -1).limit(100)
        results = []
        for doc in cursor:
            results.append(
                NotificationItem(
                    id=str(doc.get("_id")),
                    user_id=doc.get("user_id", user_id),
                    complaint_id=doc.get("complaint_id"),
                    title=doc.get("title", "Notification"),
                    message=doc.get("message", ""),
                    type=doc.get("type", "general"),
                    read=bool(doc.get("read", False)),
                    ts=doc.get("ts")
                )
            )
        return results
    except Exception as e:
        logger.error(f"Error fetching notifications: {e}")
        return []


@router.patch("/{notification_id}/read")
def mark_notification_read(
    notification_id: str,
    current_user: dict = Depends(get_current_active_user)
):
    """Mark a notification as read"""
    return _update_read_status(notification_id, current_user["user_id"], True)


@router.patch("/{notification_id}")
def update_notification(
    notification_id: str,
    payload: NotificationUpdate,
    current_user: dict = Depends(get_current_active_user)
):
    """Update notification read status"""
    return _update_read_status(notification_id, current_user["user_id"], payload.read)


def _update_read_status(notification_id: str, user_id: int, read_status: bool):
    db = get_mongodb_database()
    if db is None:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Notification service is currently unavailable"
        )

    try:
        query_filter = {"user_id": user_id}
        if ObjectId.is_valid(notification_id):
            query_filter["_id"] = ObjectId(notification_id)
        else:
            query_filter["_id"] = notification_id

        result = db[NOTIFICATION_LOG].update_one(
            query_filter,
            {"$set": {"read": read_status}}
        )

        if result.matched_count == 0:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Notification not found"
            )

        return {
            "message": "Notification updated",
            "id": notification_id,
            "read": read_status
        }
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error updating notification: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error updating notification"
        )

