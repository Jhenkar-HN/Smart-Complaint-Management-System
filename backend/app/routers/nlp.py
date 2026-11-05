"""
NLP router: text suggestions for complaint creation
"""

from fastapi import APIRouter, HTTPException, Depends
import logging

from app.schemas import NLPSuggestRequest, NLPSuggestResponse
from app.deps import get_current_active_user
from app.db import get_mysql_connection
from app.services.mongo_logging import log_nlp_result
from nlp.predict import suggest_complaint_details

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/nlp", tags=["NLP"])


@router.post("/suggest", response_model=NLPSuggestResponse)
def suggest_complaint(
    request: NLPSuggestRequest,
    current_user: dict = Depends(get_current_active_user)
):
    """Analyze complaint text and return category, priority, room, and asset suggestions"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor()

        # Fetch rooms for fuzzy matching
        cursor.execute("SELECT room_id, room_no, name FROM room")
        rooms_list = cursor.fetchall()

        # Fetch assets for fuzzy matching
        cursor.execute("SELECT asset_id, name FROM asset")
        assets_list = cursor.fetchall()

        cursor.close()
        conn.close()

        result = suggest_complaint_details(request.text, rooms_list=rooms_list, assets_list=assets_list)
        log_nlp_result(current_user["user_id"], request.text, result)
        return NLPSuggestResponse(**result)

    except Exception as e:
        logger.error(f"Error in NLP suggestion: {e}")
        # Even if DB lookup fails, return fallback suggestion
        result = suggest_complaint_details(request.text)
        log_nlp_result(current_user["user_id"], request.text, result)
        return NLPSuggestResponse(**result)

