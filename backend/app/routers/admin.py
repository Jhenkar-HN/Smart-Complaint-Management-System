"""
Admin management router: users, rooms, assets CRUD and status updates
"""

from fastapi import APIRouter, HTTPException, status, Depends
from typing import List, Optional
import logging

import mysql.connector

from app.schemas import (
    UserRegister,
    UserStatusUpdate,
    RoomCreate,
    AssetCreate,
    AssetStatusUpdate,
    MessageResponse
)
from app.db import get_mysql_connection
from app.deps import require_admin, require_authority, get_current_active_user
from app.security import hash_password
from app.services.mongo_logging import log_activity

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/admin", tags=["Admin Management"])


@router.get("/users")
def get_users(
    role: Optional[str] = None,
    search: Optional[str] = None,
    status_filter: Optional[str] = None,
    current_user: dict = Depends(require_admin)
):
    """List all registered users (admin only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        query = """
            SELECT u.user_id, u.name, u.email, u.identifier, u.status, u.created_at,
                   r.role_name as role
            FROM users u
            JOIN role r ON u.role_id = r.role_id
            WHERE 1=1
        """
        params = []

        if role:
            query += " AND r.role_name = %s"
            params.append(role.lower().strip())

        if status_filter:
            query += " AND u.status = %s"
            params.append(status_filter.lower().strip())

        if search:
            query += " AND (u.name LIKE %s OR u.email LIKE %s OR u.identifier LIKE %s)"
            pattern = f"%{search.strip()}%"
            params.extend([pattern, pattern, pattern])

        query += " ORDER BY u.user_id DESC LIMIT 150"

        cursor.execute(query, params)
        users = cursor.fetchall()

        cursor.close()
        conn.close()
        return users

    except Exception as e:
        logger.error(f"Error fetching users: {e}")
        raise HTTPException(status_code=500, detail="Error fetching users")


@router.post("/users", status_code=status.HTTP_201_CREATED, response_model=MessageResponse)
def create_user(user_data: UserRegister, current_user: dict = Depends(require_admin)):
    """Create an account with any role (admin only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT role_id FROM role WHERE role_name = %s", (user_data.role.value,))
        role_row = cursor.fetchone()

        cursor.execute(
            """INSERT INTO users (name, email, identifier, password_hash, role_id, status)
               VALUES (%s, %s, %s, %s, %s, 'active')""",
            (user_data.name, user_data.email, user_data.identifier,
             hash_password(user_data.password), role_row["role_id"])
        )
        new_user_id = cursor.lastrowid
        cursor.execute(
            """INSERT INTO audit_log (user_id, action, entity, entity_id)
               VALUES (%s, 'CREATE_USER', 'user', %s)""",
            (current_user["user_id"], new_user_id)
        )
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "CREATE_USER",
            entity="user",
            entity_id=new_user_id,
            details={"email": user_data.email, "role": user_data.role.value}
        )
        return MessageResponse(message=f"User '{user_data.name}' created")

    except mysql.connector.IntegrityError:
        raise HTTPException(status_code=400, detail="Email or identifier already registered")
    except Exception as e:
        logger.error(f"Error creating user: {e}")
        raise HTTPException(status_code=500, detail="Error creating user")


@router.patch("/users/{user_id}/status", response_model=MessageResponse)
def update_user_status(
    user_id: int,
    status_data: UserStatusUpdate,
    current_user: dict = Depends(require_admin)
):
    """Activate or deactivate a user (admin only)"""
    if user_id == current_user["user_id"] and status_data.status != "active":
        raise HTTPException(status_code=400, detail="You cannot deactivate your own account")

    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT user_id, name, email, status FROM users WHERE user_id = %s", (user_id,))
        user = cursor.fetchone()
        if not user:
            cursor.close()
            conn.close()
            raise HTTPException(status_code=404, detail="User not found")

        cursor.execute(
            "UPDATE users SET status = %s WHERE user_id = %s",
            (status_data.status, user_id)
        )
        cursor.execute(
            """INSERT INTO audit_log (user_id, action, entity, entity_id)
               VALUES (%s, %s, %s, %s)""",
            (current_user["user_id"], f"USER_STATUS_{status_data.status.upper()}", "user", user_id)
        )
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "UPDATE_USER_STATUS",
            entity="user",
            entity_id=user_id,
            details={"old_status": user["status"], "new_status": status_data.status}
        )
        return MessageResponse(message=f"User status updated to {status_data.status}")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error updating user status: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=500, detail="Error updating user status")


@router.get("/rooms")
def get_admin_rooms(
    search: Optional[str] = None,
    current_user: dict = Depends(get_current_active_user)
):
    """List all campus rooms with building & in-charge details"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        query = """
            SELECT r.room_id, r.room_no, r.name, r.type, r.capacity, r.floor_id, r.incharge_id,
                   f.floor_no, b.building_id, b.name as building_name,
                   u.name as incharge_name, u.email as incharge_email
            FROM room r
            JOIN floor f ON r.floor_id = f.floor_id
            JOIN building b ON f.building_id = b.building_id
            LEFT JOIN users u ON r.incharge_id = u.user_id
            WHERE 1=1
        """
        params = []
        if search:
            query += " AND (r.name LIKE %s OR r.room_no LIKE %s OR b.name LIKE %s)"
            pattern = f"%{search.strip()}%"
            params.extend([pattern, pattern, pattern])

        query += " ORDER BY b.name, f.floor_no, r.room_no"

        cursor.execute(query, params)
        rooms = cursor.fetchall()

        cursor.close()
        conn.close()
        return rooms

    except Exception as e:
        logger.error(f"Error fetching admin rooms: {e}")
        raise HTTPException(status_code=500, detail="Error fetching rooms")


@router.post("/rooms", status_code=status.HTTP_201_CREATED, response_model=MessageResponse)
def create_room(
    room_data: RoomCreate,
    current_user: dict = Depends(require_admin)
):
    """Create a new room (admin only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Validate floor exists
        cursor.execute("SELECT floor_id FROM floor WHERE floor_id = %s", (room_data.floor_id,))
        if not cursor.fetchone():
            cursor.close()
            conn.close()
            raise HTTPException(status_code=400, detail="Floor not found")

        cursor.execute(
            """INSERT INTO room (floor_id, room_no, name, type, capacity, incharge_id)
               VALUES (%s, %s, %s, %s, %s, %s)""",
            (
                room_data.floor_id,
                room_data.room_no.strip(),
                room_data.name.strip(),
                room_data.type.value,
                room_data.capacity,
                room_data.incharge_id
            )
        )
        new_room_id = cursor.lastrowid
        cursor.execute(
            """INSERT INTO audit_log (user_id, action, entity, entity_id)
               VALUES (%s, 'CREATE_ROOM', 'room', %s)""",
            (current_user["user_id"], new_room_id)
        )
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "CREATE_ROOM",
            entity="room",
            entity_id=new_room_id,
            details={"room_no": room_data.room_no, "name": room_data.name}
        )
        return MessageResponse(message=f"Room '{room_data.name}' created successfully")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error creating room: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=500, detail="Error creating room")


@router.get("/assets")
def get_admin_assets(
    room_id: Optional[int] = None,
    category: Optional[str] = None,
    status_filter: Optional[str] = None,
    search: Optional[str] = None,
    current_user: dict = Depends(get_current_active_user)
):
    """List all assets with room and location details"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        query = """
            SELECT a.asset_id, a.room_id, a.name, a.category, a.installation_date, a.working_status, a.created_at,
                   r.name as room_name, r.room_no, b.name as building_name
            FROM asset a
            JOIN room r ON a.room_id = r.room_id
            JOIN floor f ON r.floor_id = f.floor_id
            JOIN building b ON f.building_id = b.building_id
            WHERE 1=1
        """
        params = []
        if room_id:
            query += " AND a.room_id = %s"
            params.append(room_id)
        if category:
            query += " AND a.category = %s"
            params.append(category.lower().strip())
        if status_filter:
            query += " AND a.working_status = %s"
            params.append(status_filter.lower().strip())
        if search:
            query += " AND (a.name LIKE %s OR r.name LIKE %s)"
            pattern = f"%{search.strip()}%"
            params.extend([pattern, pattern])

        query += " ORDER BY a.asset_id DESC LIMIT 200"

        cursor.execute(query, params)
        assets = cursor.fetchall()

        cursor.close()
        conn.close()
        return assets

    except Exception as e:
        logger.error(f"Error fetching admin assets: {e}")
        raise HTTPException(status_code=500, detail="Error fetching assets")


@router.post("/assets", status_code=status.HTTP_201_CREATED, response_model=MessageResponse)
def create_asset(
    asset_data: AssetCreate,
    current_user: dict = Depends(require_admin)
):
    """Create a new asset (admin only)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Validate room exists
        cursor.execute("SELECT room_id FROM room WHERE room_id = %s", (asset_data.room_id,))
        if not cursor.fetchone():
            cursor.close()
            conn.close()
            raise HTTPException(status_code=400, detail="Room not found")

        cursor.execute(
            """INSERT INTO asset (room_id, name, category, working_status)
               VALUES (%s, %s, %s, %s)""",
            (
                asset_data.room_id,
                asset_data.name.strip(),
                asset_data.category.value,
                asset_data.working_status
            )
        )
        new_asset_id = cursor.lastrowid
        cursor.execute(
            """INSERT INTO audit_log (user_id, action, entity, entity_id)
               VALUES (%s, 'CREATE_ASSET', 'asset', %s)""",
            (current_user["user_id"], new_asset_id)
        )
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "CREATE_ASSET",
            entity="asset",
            entity_id=new_asset_id,
            details={"name": asset_data.name, "category": asset_data.category.value}
        )
        return MessageResponse(message=f"Asset '{asset_data.name}' registered successfully")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error creating asset: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=500, detail="Error creating asset")


@router.patch("/assets/{asset_id}/status", response_model=MessageResponse)
def update_asset_status(
    asset_id: int,
    status_data: AssetStatusUpdate,
    current_user: dict = Depends(get_current_active_user)
):
    """Edit asset working status (admin, authority, staff)"""
    if current_user["role"] not in ["admin", "authority", "maintenance_staff"]:
        raise HTTPException(status_code=403, detail="Permission denied")

    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT asset_id, name, working_status FROM asset WHERE asset_id = %s", (asset_id,))
        asset = cursor.fetchone()
        if not asset:
            cursor.close()
            conn.close()
            raise HTTPException(status_code=404, detail="Asset not found")

        cursor.execute(
            "UPDATE asset SET working_status = %s WHERE asset_id = %s",
            (status_data.working_status, asset_id)
        )
        cursor.execute(
            """INSERT INTO audit_log (user_id, action, entity, entity_id)
               VALUES (%s, %s, %s, %s)""",
            (current_user["user_id"], f"ASSET_STATUS_{status_data.working_status.upper()}", "asset", asset_id)
        )
        conn.commit()

        cursor.close()
        conn.close()

        log_activity(
            current_user["user_id"],
            "UPDATE_ASSET_STATUS",
            entity="asset",
            entity_id=asset_id,
            details={"old_status": asset["working_status"], "new_status": status_data.working_status}
        )
        return MessageResponse(message=f"Asset status updated to {status_data.working_status}")

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error updating asset status: {e}")
        if 'conn' in locals():
            conn.rollback()
        raise HTTPException(status_code=500, detail="Error updating asset status")

