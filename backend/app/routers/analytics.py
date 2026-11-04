"""
Analytics router: statistics and reports for admin/authority
"""

from fastapi import APIRouter, HTTPException, Depends
from typing import List
import logging

from app.schemas import (
    ComplaintStats, BuildingStats, StaffWorkloadResponse,
    RecurringFaultResponse
)
from app.db import get_mysql_connection
from app.deps import require_authority

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/analytics", tags=["Analytics"])


@router.get("/stats", response_model=ComplaintStats)
def get_complaint_stats(current_user: dict = Depends(require_authority)):
    """Get overall complaint statistics"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("""
            SELECT
                COUNT(*) as total,
                SUM(CASE WHEN status = 'registered' THEN 1 ELSE 0 END) as registered,
                SUM(CASE WHEN status = 'assigned' THEN 1 ELSE 0 END) as assigned,
                SUM(CASE WHEN status = 'in_progress' THEN 1 ELSE 0 END) as in_progress,
                SUM(CASE WHEN status = 'resolved' THEN 1 ELSE 0 END) as resolved,
                SUM(CASE WHEN status = 'closed' THEN 1 ELSE 0 END) as closed,
                SUM(CASE WHEN status = 'reopened' THEN 1 ELSE 0 END) as reopened,
                SUM(CASE WHEN escalation_level > 0 THEN 1 ELSE 0 END) as escalated
            FROM complaint
        """)
        stats = cursor.fetchone()

        cursor.close()
        conn.close()

        return stats

    except Exception as e:
        logger.error(f"Error fetching stats: {e}")
        raise HTTPException(status_code=500, detail="Error fetching statistics")


@router.get("/buildings", response_model=List[BuildingStats])
def get_building_stats(current_user: dict = Depends(require_authority)):
    """Get complaint statistics by building"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT * FROM avg_resolution_time_by_building")
        stats = cursor.fetchall()

        cursor.close()
        conn.close()

        # Transform to match schema
        result = []
        for row in stats:
            result.append({
                "building_id": row["building_id"],
                "building_name": row["building_name"],
                "total_complaints": row["total_complaints"],
                "open_complaints": row["total_complaints"] - row["closed_complaints"],
                "avg_resolution_hours": row["avg_resolution_hours"]
            })

        return result

    except Exception as e:
        logger.error(f"Error fetching building stats: {e}")
        raise HTTPException(status_code=500, detail="Error fetching building statistics")


@router.get("/staff-workload", response_model=List[StaffWorkloadResponse])
def get_staff_workload(current_user: dict = Depends(require_authority)):
    """Get staff workload statistics"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT * FROM staff_workload ORDER BY active_complaints DESC")
        workload = cursor.fetchall()

        cursor.close()
        conn.close()

        return workload

    except Exception as e:
        logger.error(f"Error fetching staff workload: {e}")
        raise HTTPException(status_code=500, detail="Error fetching staff workload")


@router.get("/recurring-faults", response_model=List[RecurringFaultResponse])
def get_recurring_faults(current_user: dict = Depends(require_authority)):
    """Get assets with recurring faults (3+ complaints)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT * FROM recurring_faults_per_asset LIMIT 20")
        faults = cursor.fetchall()

        cursor.close()
        conn.close()

        return faults

    except Exception as e:
        logger.error(f"Error fetching recurring faults: {e}")
        raise HTTPException(status_code=500, detail="Error fetching recurring faults")


@router.get("/escalations")
def get_escalated_complaints(current_user: dict = Depends(require_authority)):
    """Get escalated complaints"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT * FROM escalated_complaints")
        escalations = cursor.fetchall()

        cursor.close()
        conn.close()

        return escalations

    except Exception as e:
        logger.error(f"Error fetching escalations: {e}")
        raise HTTPException(status_code=500, detail="Error fetching escalations")


@router.post("/run-escalation-check")
def trigger_escalation_check(current_user: dict = Depends(require_authority)):
    """Manually trigger escalation check (for demo purposes)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor()

        cursor.callproc('run_escalation_check')
        conn.commit()

        cursor.close()
        conn.close()

        return {"message": "Escalation check completed"}

    except Exception as e:
        logger.error(f"Error running escalation check: {e}")
        raise HTTPException(status_code=500, detail="Error running escalation check")
