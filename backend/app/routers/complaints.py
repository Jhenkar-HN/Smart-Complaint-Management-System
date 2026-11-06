"""
Complaints router: create, view, update, assign, feedback
"""

from fastapi import APIRouter, HTTPException, status, Depends, UploadFile, File, Form, Request
from typing import List, Optional
import logging
import os
import uuid
import json
from datetime import datetime, timezone

import mysql.connector
from pydantic import ValidationError

from app.schemas import (
    ComplaintCreate, ComplaintResponse, ComplaintDetailResponse,
    ComplaintAssign, ComplaintStatusUpdate, FeedbackCreate,
    StatusHistoryResponse, MessageResponse, PriorityUpdate
)
from app.db import get_mysql_connection, get_mongodb_database, ATTACHMENT_METADATA
from app.deps import get_current_active_user, require_admin, require_authority
from app.security import validate_file_upload, sanitize_filename
from app.config import settings
from app.services.mongo_logging import log_activity
from app.services.notifier import notify

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/complaints", tags=["Complaints"])


LOCAL_ATTACHMENTS_FILE = os.path.join(settings.UPLOAD_DIR, "attachments_metadata.json")

PHOTO_KINDS = {"report", "completion"}
# Staff work on a complaint through these statuses. The other transitions have their own routes:
# assigned -> POST /assign (authority/admin), closed/reopened -> POST /feedback (reporter).
WORK_STATUSES = {"in_progress", "resolved"}


def can_access_complaint(cursor, complaint: dict, user: dict) -> bool:
    """Who may see a complaint: same rules as the list endpoint. complaint is a complaint_detail_v row."""
    role = user["role"]
    user_id = user["user_id"]

    if role in ("admin", "authority") or complaint["reporter_id"] == user_id:
        return True
    if role == "maintenance_staff":
        return complaint.get("staff_id") == user_id
    if role == "faculty":
        if complaint.get("incharge_id") == user_id:
            return True
        cursor.execute(
            "SELECT 1 FROM faculty WHERE user_id = %s AND staffroom_id = %s",
            (user_id, complaint["room_id"])
        )
        return cursor.fetchone() is not None
    return False


def _business_rule_message(error: Exception) -> Optional[str]:
    """Text of a rule violation raised by a trigger or procedure (SIGNAL SQLSTATE '45000')."""
    if isinstance(error, mysql.connector.Error) and error.sqlstate == "45000":
        return error.msg
    return None


def _photo_for_client(doc: dict) -> dict:
    """API view of an attachment record: leaves out server paths and internal fields."""
    filename = doc.get("filename", "")
    return {
        "photo_id": str(doc.get("_id") or filename),
        "complaint_id": doc.get("complaint_id"),
        "photo_type": doc.get("kind", "report"),
        "file_path": f"uploads/{filename}",
        "filename": filename,
        "original_name": doc.get("original_name"),
        "size": doc.get("size"),
        "mime": doc.get("mime"),
        "uploaded_at": str(doc.get("ts", "")),
    }


def find_attachment_complaint_id(filename: str) -> Optional[int]:
    """Which complaint a stored photo belongs to (MongoDB, else the local index)."""
    db = get_mongodb_database()
    if db is not None:
        try:
            doc = db[ATTACHMENT_METADATA].find_one({"filename": filename}, {"complaint_id": 1})
            if doc:
                return doc.get("complaint_id")
        except Exception as e:
            logger.warning(f"MongoDB query failed: {e}")
    try:
        if os.path.exists(LOCAL_ATTACHMENTS_FILE):
            with open(LOCAL_ATTACHMENTS_FILE, 'r', encoding='utf-8') as f:
                for item in json.load(f):
                    if item.get("filename") == filename:
                        return item.get("complaint_id")
    except Exception as e:
        logger.warning(f"Could not read local attachment index: {e}")
    return None


def _save_local_attachment(metadata: dict):
    try:
        os.makedirs(settings.UPLOAD_DIR, exist_ok=True)
        items = []
        if os.path.exists(LOCAL_ATTACHMENTS_FILE):
            with open(LOCAL_ATTACHMENTS_FILE, 'r', encoding='utf-8') as f:
                items = json.load(f)
        serializable = {
            k: str(v) if isinstance(v, datetime) or str(type(v)).find("ObjectId") != -1 else v
            for k, v in metadata.items()
        }
        items.append(serializable)
        with open(LOCAL_ATTACHMENTS_FILE, 'w', encoding='utf-8') as f:
            json.dump(items, f, indent=2)
    except Exception as e:
        logger.warning(f"Could not persist local attachment index: {e}")


def _get_local_attachments(complaint_id: int) -> list:
    try:
        if os.path.exists(LOCAL_ATTACHMENTS_FILE):
            with open(LOCAL_ATTACHMENTS_FILE, 'r', encoding='utf-8') as f:
                items = json.load(f)
            return [it for it in items if it.get("complaint_id") == complaint_id]
    except Exception as e:
        logger.warning(f"Could not read local attachment index: {e}")
    return []


def save_upload_file(upload_file, complaint_id: int, kind: str, user_id: int) -> dict:
    """Save uploaded file and store metadata in MongoDB and local fallback"""
    try:
        # Read file content safely
        if hasattr(upload_file, "file") and hasattr(upload_file.file, "seek"):
            upload_file.file.seek(0)
        content = upload_file.file.read() if hasattr(upload_file, "file") else upload_file.read()

        # Validate file
        is_valid, error_msg = validate_file_upload(upload_file.filename, content)
        if not is_valid:
            raise ValueError(error_msg)

        # Generate unique filename
        ext = upload_file.filename.rsplit('.', 1)[1].lower() if '.' in upload_file.filename else 'jpg'
        unique_filename = f"{uuid.uuid4().hex}.{ext}"

        # Ensure upload directory exists
        os.makedirs(settings.UPLOAD_DIR, exist_ok=True)

        # Save file
        file_path = os.path.join(settings.UPLOAD_DIR, unique_filename)
        with open(file_path, 'wb') as f:
            f.write(content)

        # Store metadata in MongoDB
        metadata = {
            "complaint_id": complaint_id,
            "kind": kind,  # 'report' or 'completion'
            "filename": unique_filename,
            "original_name": sanitize_filename(upload_file.filename),
            "size": len(content),
            "mime": "image/png" if ext == "png" else "image/jpeg",
            "storage_path": file_path,
            "uploaded_by": user_id,
            "ts": datetime.now(timezone.utc)
        }

        db = get_mongodb_database()
        if db is not None:
            try:
                db[ATTACHMENT_METADATA].insert_one(metadata)
            except Exception as me:
                logger.warning(f"MongoDB insert failed: {me}")

        _save_local_attachment(metadata)

        return {
            "filename": unique_filename,
            "original_name": metadata["original_name"],
            "size": len(content)
        }

    except ValueError:
        raise
    except Exception as e:
        logger.error(f"Error saving upload: {e}")
        raise


@router.post("", response_model=ComplaintResponse, status_code=status.HTTP_201_CREATED)
async def create_complaint(
    request: Request,
    current_user: dict = Depends(get_current_active_user)
):
    """Create a new complaint (supports JSON and Multipart Form with photo)"""
    try:
        content_type = request.headers.get("content-type", "")
        photo = None

        if "application/json" in content_type:
            try:
                data = await request.json()
            except ValueError:
                raise HTTPException(status_code=422, detail="Request body is not valid JSON")
            if not isinstance(data, dict):
                raise HTTPException(status_code=422, detail="Request body must be a JSON object")
            raw = {k: data.get(k) for k in ("room_id", "asset_id", "category", "description", "priority")}
        else:
            form = await request.form()
            raw = {k: form.get(k) for k in ("room_id", "asset_id", "category", "description", "priority")}
            if raw["asset_id"] in ("", "null"):
                raw["asset_id"] = None
            raw_photo = form.get("photo") or form.get("file")
            if hasattr(raw_photo, "filename") and raw_photo.filename:
                photo = raw_photo

        # Normalise, then validate with the same Pydantic schema for JSON and form requests
        raw["category"] = str(raw["category"] or "").strip().lower()
        raw["description"] = str(raw["description"] or "").strip()
        raw["priority"] = str(raw["priority"] or "medium").strip().lower()
        try:
            payload = ComplaintCreate(**raw)
        except ValidationError as ve:
            problems = "; ".join(
                f"{'.'.join(str(p) for p in err['loc'])}: {err['msg']}" for err in ve.errors()
            )
            raise HTTPException(status_code=422, detail=problems)

        room_id = payload.room_id
        asset_id = payload.asset_id
        category = payload.category.value
        description = payload.description
        priority = payload.priority.value

        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT 1 FROM room WHERE room_id = %s", (room_id,))
        if not cursor.fetchone():
            raise HTTPException(status_code=400, detail="Room not found")

        # Get category_id
        cursor.execute("SELECT category_id FROM complaint_category WHERE LOWER(name) = %s", (category,))
        cat_row = cursor.fetchone()
        if not cat_row:
            raise HTTPException(status_code=400, detail=f"Invalid category: {category}")

        # Insert complaint
        cursor.execute(
            """INSERT INTO complaint (reporter_id, room_id, asset_id, category_id, description, priority)
               VALUES (%s, %s, %s, %s, %s, %s)""",
            (current_user["user_id"], room_id, asset_id, cat_row["category_id"], description, priority)
        )
        complaint_id = cursor.lastrowid
        conn.commit()

        # Save photo if provided
        if photo and photo.filename:
            try:
                save_upload_file(photo, complaint_id, "report", current_user["user_id"])
            except Exception as e:
                logger.warning(f"Photo upload failed: {e}")

        # Fetch created complaint with details
        cursor.execute("SELECT * FROM complaint_detail_v WHERE complaint_id = %s", (complaint_id,))
        complaint = cursor.fetchone()

        cursor.close()
        conn.close()

        logger.info(f"Complaint created: {complaint_id} by user {current_user['user_id']}")
        log_activity(
            current_user["user_id"],
            "CREATE_COMPLAINT",
            entity="complaint",
            entity_id=complaint_id,
            details={"room_id": room_id, "category": category, "priority": priority}
        )
        return complaint

    except HTTPException:
        raise
    except Exception as e:
        if 'conn' in locals():
            conn.rollback()
        rule = _business_rule_message(e)  # e.g. asset does not belong to the room (trigger)
        if rule:
            raise HTTPException(status_code=400, detail=rule)
        logger.error(f"Error creating complaint: {e}")
        raise HTTPException(status_code=500, detail="Error creating complaint")


@router.get("", response_model=List[ComplaintResponse])
def get_complaints(
    status_filter: Optional[str] = None,
    priority: Optional[str] = None,
    escalated: Optional[bool] = None,
    my_rooms: Optional[bool] = None,
    current_user: dict = Depends(get_current_active_user)
):
    """Get complaints based on user role and filters"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Build query based on role
        query = "SELECT * FROM complaint_detail_v WHERE 1=1"
        params = []

        role = current_user["role"]

        if role == "student":
            query += " AND reporter_id = %s"
            params.append(current_user["user_id"])
        elif role == "faculty":
            if my_rooms:
                # Complaints for rooms where faculty is incharge or seated in staffroom
                query += """ AND (incharge_id = %s OR room_id IN (
                    SELECT staffroom_id FROM faculty WHERE user_id = %s AND staffroom_id IS NOT NULL
                ))"""
                params.extend([current_user["user_id"], current_user["user_id"]])
            else:
                # Default faculty view: own complaints + incharge rooms
                query += " AND (reporter_id = %s OR incharge_id = %s)"
                params.extend([current_user["user_id"], current_user["user_id"]])
        elif role == "maintenance_staff":
            # Staff sees assigned complaints
            query += " AND staff_id = %s"
            params.append(current_user["user_id"])
        # admin and authority see all by default

        if escalated:
            query += " AND escalation_level > 0"

        if status_filter:
            query += " AND status = %s"
            params.append(status_filter)

        if priority:
            query += " AND priority = %s"
            params.append(priority)

        query += " ORDER BY created_at DESC LIMIT 100"

        cursor.execute(query, params)
        complaints = cursor.fetchall()

        cursor.close()
        conn.close()

        return complaints

    except Exception as e:
        logger.error(f"Error fetching complaints: {e}")
        raise HTTPException(status_code=500, detail="Error fetching complaints")


@router.get("/{complaint_id}", response_model=ComplaintDetailResponse)
def get_complaint_detail(
    complaint_id: int,
    current_user: dict = Depends(get_current_active_user)
):
    """Get detailed complaint information with history and photos"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Fetch complaint
        cursor.execute("SELECT * FROM complaint_detail_v WHERE complaint_id = %s", (complaint_id,))
        complaint = cursor.fetchone()

        if not complaint:
            raise HTTPException(status_code=404, detail="Complaint not found")

        # Check access permission
        if not can_access_complaint(cursor, complaint, current_user):
            raise HTTPException(status_code=403, detail="Access denied")

        # Fetch status history
        cursor.execute(
            """SELECT sh.*, u.name as changed_by_name
               FROM status_history sh
               JOIN users u ON sh.changed_by = u.user_id
               WHERE sh.complaint_id = %s
               ORDER BY sh.changed_at ASC""",
            (complaint_id,)
        )
        status_history = cursor.fetchall()

        cursor.close()
        conn.close()

        # Fetch photos from MongoDB or local fallback
        docs = []
        db = get_mongodb_database()
        if db is not None:
            try:
                docs = list(db[ATTACHMENT_METADATA].find({"complaint_id": complaint_id}))
            except Exception as e:
                logger.warning(f"MongoDB query failed: {e}")
        if not docs:
            docs = _get_local_attachments(complaint_id)
        photos = [_photo_for_client(doc) for doc in docs]

        return ComplaintDetailResponse(
            complaint=complaint,
            status_history=status_history,
            photos=photos
        )

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error fetching complaint detail: {e}")
        raise HTTPException(status_code=500, detail="Error fetching complaint detail")


@router.post("/{complaint_id}/assign", response_model=MessageResponse)
def assign_complaint(
    complaint_id: int,
    assignment: ComplaintAssign,
    current_user: dict = Depends(require_authority)
):
    """Assign complaint to maintenance staff (admin/authority only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor()

        # Call stored procedure
        cursor.callproc('assign_complaint', [
            complaint_id,
            assignment.staff_id,
            current_user["user_id"],
            assignment.remarks
        ])
        cursor.execute("SELECT reporter_id FROM complaint WHERE complaint_id = %s", (complaint_id,))
        rep_row = cursor.fetchone()
        reporter_id = rep_row[0] if rep_row else None
        conn.commit()

        cursor.close()
        conn.close()

        logger.info(f"Complaint {complaint_id} assigned to {assignment.staff_id}")

        log_activity(
            current_user["user_id"],
            "ASSIGN_COMPLAINT",
            entity="complaint",
            entity_id=complaint_id,
            details={"staff_id": assignment.staff_id, "remarks": assignment.remarks}
        )
        notify(
            user_id=assignment.staff_id,
            complaint_id=complaint_id,
            title="Complaint Assigned",
            message=f"Complaint #{complaint_id} has been assigned to you. Remarks: {assignment.remarks or 'N/A'}",
            notif_type="assignment"
        )
        if reporter_id:
            notify(
                user_id=reporter_id,
                complaint_id=complaint_id,
                title="Complaint Assigned",
                message=f"Complaint #{complaint_id} has been assigned to maintenance staff.",
                notif_type="assignment"
            )

        return MessageResponse(message="Complaint assigned successfully")

    except Exception as e:
        if 'conn' in locals():
            conn.rollback()
        rule = _business_rule_message(e)
        if rule:
            raise HTTPException(status_code=400, detail=rule)
        logger.error(f"Error assigning complaint: {e}")
        raise HTTPException(status_code=500, detail="Error assigning complaint")


@router.patch("/{complaint_id}/priority", response_model=MessageResponse)
def update_complaint_priority(
    complaint_id: int,
    priority_data: PriorityUpdate,
    current_user: dict = Depends(get_current_active_user)
):
    """Update complaint priority (authority / admin only)"""
    if current_user["role"] not in ["authority", "admin"]:
        raise HTTPException(status_code=403, detail="Permission denied")

    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT complaint_id, priority FROM complaint WHERE complaint_id = %s", (complaint_id,))
        complaint = cursor.fetchone()
        if not complaint:
            cursor.close()
            conn.close()
            raise HTTPException(status_code=404, detail="Complaint not found")

        prio_val = priority_data.priority.value
        old_prio = complaint["priority"]

        cursor.callproc('update_complaint_priority', [complaint_id, prio_val, current_user["user_id"]])
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "UPDATE_PRIORITY",
            entity="complaint",
            entity_id=complaint_id,
            details={"old_priority": old_prio, "new_priority": prio_val}
        )
        return MessageResponse(message=f"Priority updated to {prio_val}")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error updating priority: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=500, detail="Error updating priority")


@router.patch("/{complaint_id}/status", response_model=MessageResponse)
def update_complaint_status(
    complaint_id: int,
    status_update: ComplaintStatusUpdate,
    current_user: dict = Depends(get_current_active_user)
):
    """Move a complaint to in_progress or resolved (assigned staff, authority, admin)"""
    role = current_user["role"]
    if role not in ("maintenance_staff", "authority", "admin"):
        raise HTTPException(status_code=403, detail="Only staff or authority can update status")

    if status_update.status.value not in WORK_STATUSES:
        raise HTTPException(
            status_code=400,
            detail="Status can only be set to in_progress or resolved here. "
                   "Use /assign to assign and /feedback to close or reopen."
        )

    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Verify access
        cursor.execute("SELECT * FROM complaint WHERE complaint_id = %s", (complaint_id,))
        complaint = cursor.fetchone()

        if not complaint:
            raise HTTPException(status_code=404, detail="Complaint not found")

        if role == "maintenance_staff":
            # Staff can only update assigned complaints
            cursor.execute(
                """SELECT 1 FROM assignment
                   WHERE complaint_id = %s AND staff_id = %s AND is_active = TRUE""",
                (complaint_id, current_user["user_id"])
            )
            if not cursor.fetchone():
                raise HTTPException(status_code=403, detail="Not assigned to you")

        # Update status
        cursor.execute("SELECT staff_id FROM assignment WHERE complaint_id = %s AND is_active = TRUE", (complaint_id,))
        staff_row = cursor.fetchone()
        staff_id = staff_row["staff_id"] if staff_row else None

        cursor.callproc('update_complaint_status', [
            complaint_id,
            status_update.status.value,
            current_user["user_id"],
            status_update.remarks
        ])
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "UPDATE_STATUS",
            entity="complaint",
            entity_id=complaint_id,
            details={"status": status_update.status.value, "remarks": status_update.remarks}
        )
        if complaint.get("reporter_id"):
            notify(
                user_id=complaint["reporter_id"],
                complaint_id=complaint_id,
                title="Complaint Status Updated",
                message=f"Complaint #{complaint_id} status updated to {status_update.status.value}.",
                notif_type="status_change"
            )
        if staff_id and staff_id != current_user["user_id"]:
            notify(
                user_id=staff_id,
                complaint_id=complaint_id,
                title="Complaint Status Updated",
                message=f"Complaint #{complaint_id} status updated to {status_update.status.value}.",
                notif_type="status_change"
            )

        return MessageResponse(message="Status updated successfully")

    except HTTPException:
        raise
    except Exception as e:
        if 'conn' in locals():
            conn.rollback()
        rule = _business_rule_message(e)  # e.g. invalid transition (trigger)
        if rule:
            raise HTTPException(status_code=400, detail=rule)
        logger.error(f"Error updating status: {e}")
        raise HTTPException(status_code=500, detail="Error updating status")


@router.post("/{complaint_id}/feedback", response_model=MessageResponse)
def submit_feedback(
    complaint_id: int,
    feedback: FeedbackCreate,
    current_user: dict = Depends(get_current_active_user)
):
    """Submit feedback on resolved complaint (reporter only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Verify complaint is resolved and user is reporter
        cursor.execute(
            "SELECT reporter_id, status FROM complaint WHERE complaint_id = %s",
            (complaint_id,)
        )
        complaint = cursor.fetchone()

        if not complaint:
            raise HTTPException(status_code=404, detail="Complaint not found")

        if complaint["reporter_id"] != current_user["user_id"]:
            raise HTTPException(status_code=403, detail="Only reporter can give feedback")

        if complaint["status"] != "resolved":
            raise HTTPException(status_code=400, detail="Complaint must be resolved")

        cursor.execute(
            "SELECT staff_id FROM assignment WHERE complaint_id = %s AND is_active = TRUE",
            (complaint_id,)
        )
        staff_row = cursor.fetchone()

        # Call stored procedure
        cursor.callproc('close_complaint', [
            complaint_id,
            current_user["user_id"],
            feedback.rating,
            feedback.comment,
            feedback.accept
        ])
        conn.commit()

        cursor.close()
        conn.close()

        status_msg = "closed" if feedback.accept else "reopened"
        log_activity(
            current_user["user_id"],
            f"FEEDBACK_{status_msg.upper()}",
            entity="complaint",
            entity_id=complaint_id,
            details={"rating": feedback.rating, "accept": feedback.accept}
        )
        if staff_row:
            notify(
                user_id=staff_row["staff_id"],
                complaint_id=complaint_id,
                title="Feedback Received",
                message=f"Complaint #{complaint_id} was {status_msg} by the reporter "
                        f"(rating {feedback.rating}/5).",
                notif_type="feedback"
            )
        return MessageResponse(message=f"Feedback submitted, complaint {status_msg}")

    except HTTPException:
        raise
    except Exception as e:
        if 'conn' in locals():
            conn.rollback()
        rule = _business_rule_message(e)
        if rule:
            raise HTTPException(status_code=400, detail=rule)
        logger.error(f"Error submitting feedback: {e}")
        raise HTTPException(status_code=500, detail="Error submitting feedback")


async def _save_complaint_photo(complaint_id: int, request: Request, current_user: dict, kind: Optional[str] = None):
    """Authorize and store one photo. kind is 'report' or 'completion' (from the request if None)."""
    form = await request.form()
    photo = form.get("photo") or form.get("file")
    if not hasattr(photo, "filename") or not photo.filename:
        raise HTTPException(status_code=400, detail="No photo file provided")

    kind = kind or request.query_params.get("photo_type") or form.get("photo_type") or "report"
    if kind not in PHOTO_KINDS:
        raise HTTPException(status_code=400, detail="photo_type must be report or completion")

    conn = get_mysql_connection()
    cursor = conn.cursor(dictionary=True)
    cursor.execute("SELECT * FROM complaint_detail_v WHERE complaint_id = %s", (complaint_id,))
    complaint = cursor.fetchone()
    if not complaint:
        raise HTTPException(status_code=404, detail="Complaint not found")

    role = current_user["role"]
    if kind == "completion":
        # Evidence of finished work: only the assigned staff member or authority/admin
        allowed = role in ("admin", "authority") or (
            role == "maintenance_staff" and complaint.get("staff_id") == current_user["user_id"]
        )
    else:
        allowed = can_access_complaint(cursor, complaint, current_user)
    if not allowed:
        raise HTTPException(status_code=403, detail="Not allowed to add photos to this complaint")

    cursor.close()
    conn.close()

    try:
        save_upload_file(photo, complaint_id, kind, current_user["user_id"])
    except ValueError as ve:
        raise HTTPException(status_code=400, detail=str(ve))

    log_activity(
        current_user["user_id"],
        "UPLOAD_PHOTO",
        entity="complaint",
        entity_id=complaint_id,
        details={"photo_type": kind, "filename": photo.filename}
    )


@router.post("/{complaint_id}/photos", response_model=MessageResponse)
@router.post("/{complaint_id}/upload-photo", response_model=MessageResponse)
@router.post("/upload-photo/{complaint_id}", response_model=MessageResponse)
async def upload_complaint_photo(
    complaint_id: int,
    request: Request,
    current_user: dict = Depends(get_current_active_user)
):
    """Upload photo attachment for a complaint (report or completion)"""
    await _save_complaint_photo(complaint_id, request, current_user)
    return MessageResponse(message="Photo uploaded successfully")


@router.post("/{complaint_id}/completion-photo", response_model=MessageResponse)
async def upload_completion_photo(
    complaint_id: int,
    request: Request,
    current_user: dict = Depends(get_current_active_user)
):
    """Upload completion photo (assigned staff, authority, admin)"""
    await _save_complaint_photo(complaint_id, request, current_user, kind="completion")
    return MessageResponse(message="Completion photo uploaded successfully")
