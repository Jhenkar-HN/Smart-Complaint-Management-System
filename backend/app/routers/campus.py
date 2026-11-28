"""
Campus router: buildings, floors, rooms, assets
"""

from fastapi import APIRouter, HTTPException, status, Depends
from typing import List
import logging

from app.schemas import BuildingResponse, FloorResponse, RoomResponse, AssetResponse
from app.db import get_mysql_connection
from app.deps import get_current_active_user

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/campus", tags=["Campus"])


@router.get("/buildings", response_model=List[BuildingResponse])
def get_buildings(current_user: dict = Depends(get_current_active_user)):
    """Get all buildings"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT * FROM building ORDER BY name")
        buildings = cursor.fetchall()

        cursor.close()
        conn.close()

        return buildings

    except Exception as e:
        logger.error(f"Error fetching buildings: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error fetching buildings"
        )


@router.get("/buildings/{building_id}/floors", response_model=List[FloorResponse])
def get_floors(building_id: int, current_user: dict = Depends(get_current_active_user)):
    """Get all floors in a building"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute(
            "SELECT * FROM floor WHERE building_id = %s ORDER BY floor_no",
            (building_id,)
        )
        floors = cursor.fetchall()

        cursor.close()
        conn.close()

        return floors

    except Exception as e:
        logger.error(f"Error fetching floors: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error fetching floors"
        )


@router.get("/floors/{floor_id}/rooms", response_model=List[RoomResponse])
def get_rooms(floor_id: int, current_user: dict = Depends(get_current_active_user)):
    """Get all rooms on a floor"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute(
            """SELECT r.*, u.name as incharge_name
               FROM room r
               LEFT JOIN users u ON r.incharge_id = u.user_id
               WHERE r.floor_id = %s
               ORDER BY FIELD(r.type, 'washroom', 'staircase', 'lift'),
                        LENGTH(r.room_no), r.room_no""",
            (floor_id,)
        )
        rooms = cursor.fetchall()

        cursor.close()
        conn.close()

        return rooms

    except Exception as e:
        logger.error(f"Error fetching rooms: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error fetching rooms"
        )


@router.get("/rooms/{room_id}/assets", response_model=List[AssetResponse])
def get_assets(room_id: int, current_user: dict = Depends(get_current_active_user)):
    """Get all assets in a room"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute(
            # Creation order keeps "Desktop PC 2" before "Desktop PC 10"
            "SELECT * FROM asset WHERE room_id = %s ORDER BY asset_id",
            (room_id,)
        )
        assets = cursor.fetchall()

        cursor.close()
        conn.close()

        return assets

    except Exception as e:
        logger.error(f"Error fetching assets: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error fetching assets"
        )
