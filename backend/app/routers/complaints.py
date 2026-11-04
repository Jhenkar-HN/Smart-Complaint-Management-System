"""
Complaints router: create, view, update, assign, feedback
"""

from fastapi import APIRouter, HTTPException, status, Depends, UploadFile, File, Form
from typing import List, Optional
import logging
import os
import uuid
from datetime import datetime

from app.schemas import (
    ComplaintCreate, ComplaintResponse, ComplaintDetailResponse,
    ComplaintAssign, ComplaintStatusUpdate, FeedbackCreate,
    StatusHistoryResponse, MessageResponse
)
from app.db import get_mysql_connection, get_mongodb_database, ATTACHMENT_METADATA
from app.deps import get_current_active_user, require_admin, require_authority
from app.security import validate_file_upload, sanitize_filename
from app.config import settings

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/complaints", tags=["Complaints"])


def save_upload_file(upload_file: UploadFile, complaint_id: int, kind: str, user_id: int) -> dict:
    """Save uploaded file and store metadata in MongoDB"""
    try:
        # Read file content
        content = upload_file.file.read()

        # Validate file
        is_valid, error_msg = validate_file_upload(upload_file.filename, content)
        if not is_valid:
            raise ValueError(error_msg)

        # Generate unique filename
        ext = upload_file.filename.rsplit('.', 1)[1].lower()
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
            "mime": upload_file.content_type,
            "storage_path": file_path,
            "uploaded_by": user_id,
            "ts": datetime.utcnow()
        }

        db = get_mongodb_database()
        if db:
            db[ATTACHMENT_METADATA].insert_one(metadata)

        return {
            "filename": unique_filename,
            "original_name": metadata["original_name"],
            "size": len(content)
        }

    except Exception as e:
        logger.error(f"Error saving upload: {e}")
        raise


@router.post("", response_model=ComplaintResponse, status_code=status.HTTP_201_CREATED)
async def create_complaint(
    room_id: int = Form(...),
    asset_id: Optional[int] = Form(None),
    category: str = Form(...),
    description: str = Form(...),
    priority: str = Form("medium"),
    photo: Optional[UploadFile] = File(None),
    current_user: dict = Depends(get_current_active_user)
):
    """Create a new complaint with optional photo"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Get category_id
        cursor.execute("SELECT category_id FROM complaint_category WHERE name = %s", (category,))
        cat_row = cursor.fetchone()
        if not cat_row:
            raise HTTPException(status_code=400, detail="Invalid category")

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
        return complaint

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error creating complaint: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.get("", response_model=List[ComplaintResponse])
def get_complaints(
    status_filter: Optional[str] = None,
    priority: Optional[str] = None,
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
            # Faculty can see own complaints + complaints in their lab/staff room
            query += " AND (reporter_id = %s OR incharge_id = %s)"
            params.extend([current_user["user_id"], current_user["user_id"]])
        elif role == "maintenance_staff":
            # Staff sees assigned complaints
            query += " AND staff_id = %s"
            params.append(current_user["user_id"])
        # admin and authority see all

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
        role = current_user["role"]
        if role == "student" and complaint["reporter_id"] != current_user["user_id"]:
            raise HTTPException(status_code=403, detail="Access denied")
        elif role == "maintenance_staff" and complaint["staff_id"] != current_user["user_id"]:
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

        # Fetch photos from MongoDB
        photos = []
        db = get_mongodb_database()
        if db:
            photos_cursor = db[ATTACHMENT_METADATA].find({"complaint_id": complaint_id})
            photos = list(photos_cursor)
            for photo in photos:
                photo["_id"] = str(photo["_id"])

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
        conn.commit()

        cursor.close()
        conn.close()

        logger.info(f"Complaint {complaint_id} assigned to {assignment.staff_id}")
        return MessageResponse(message="Complaint assigned successfully")

    except Exception as e:
        error_msg = str(e)
        logger.error(f"Error assigning complaint: {error_msg}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=400, detail=error_msg)


@router.patch("/{complaint_id}/status", response_model=MessageResponse)
def update_complaint_status(
    complaint_id: int,
    status_update: ComplaintStatusUpdate,
    current_user: dict = Depends(get_current_active_user)
):
    """Update complaint status (staff/authority)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Verify access
        cursor.execute("SELECT * FROM complaint WHERE complaint_id = %s", (complaint_id,))
        complaint = cursor.fetchone()

        if not complaint:
            raise HTTPException(status_code=404, detail="Complaint not found")

        role = current_user["role"]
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
        cursor.callproc('update_complaint_status', [
            complaint_id,
            status_update.status.value,
            current_user["user_id"],
            status_update.remarks
        ])
        conn.commit()

        cursor.close()
        conn.close()

        return MessageResponse(message="Status updated successfully")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error updating status: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=400, detail=str(e))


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
        return MessageResponse(message=f"Feedback submitted, complaint {status_msg}")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error submitting feedback: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=400, detail=str(e))


@router.post("/{complaint_id}/completion-photo", response_model=MessageResponse)
async def upload_completion_photo(
    complaint_id: int,
    photo: UploadFile = File(...),
    current_user: dict = Depends(get_current_active_user)
):
    """Upload completion photo (staff only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Verify staff is assigned
        if current_user["role"] == "maintenance_staff":
            cursor.execute(
                """SELECT 1 FROM assignment
                   WHERE complaint_id = %s AND staff_id = %s AND is_active = TRUE""",
                (complaint_id, current_user["user_id"])
            )
            if not cursor.fetchone():
                raise HTTPException(status_code=403, detail="Not assigned to you")

        cursor.close()
        conn.close()

        # Save photo
        save_upload_file(photo, complaint_id, "completion", current_user["user_id"])

        return MessageResponse(message="Completion photo uploaded successfully")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error uploading photo: {e}")
        raise HTTPException(status_code=400, detail=str(e))
