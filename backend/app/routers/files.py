"""
Files router: serves uploaded complaint photos to users allowed to see the complaint.
"""

from fastapi import APIRouter, HTTPException, Depends
from fastapi.responses import FileResponse
import logging
import os
import re

from app.config import settings
from app.db import get_mysql_connection
from app.deps import get_current_active_user
from app.routers.complaints import can_access_complaint, find_attachment_complaint_id

logger = logging.getLogger(__name__)

router = APIRouter(tags=["Files"])

# Stored names are always <uuid4 hex>.<ext>, so anything else (including the metadata
# index that lives in the same folder, or a traversal attempt) is simply not a photo.
_STORED_NAME = re.compile(r"^[0-9a-f]{32}\.(jpg|jpeg|png)$")
_MEDIA_TYPES = {"jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png"}


@router.get("/uploads/{filename}")
def get_uploaded_photo(filename: str, current_user: dict = Depends(get_current_active_user)):
    """Download a complaint photo. Requires access to the complaint it belongs to."""
    if not _STORED_NAME.match(filename):
        raise HTTPException(status_code=404, detail="File not found")

    complaint_id = find_attachment_complaint_id(filename)
    if complaint_id is None:
        raise HTTPException(status_code=404, detail="File not found")

    conn = get_mysql_connection()
    cursor = conn.cursor(dictionary=True)
    cursor.execute("SELECT * FROM complaint_detail_v WHERE complaint_id = %s", (complaint_id,))
    complaint = cursor.fetchone()
    allowed = complaint is not None and can_access_complaint(cursor, complaint, current_user)
    cursor.close()
    conn.close()

    if not allowed:
        raise HTTPException(status_code=403, detail="Access denied")

    path = os.path.join(settings.UPLOAD_DIR, filename)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="File not found")

    return FileResponse(
        path,
        media_type=_MEDIA_TYPES[filename.rsplit(".", 1)[1]],
        headers={"X-Content-Type-Options": "nosniff", "Cache-Control": "private, no-store"},
    )
