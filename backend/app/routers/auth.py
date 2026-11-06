"""
Authentication router: login, register, token management
"""

from fastapi import APIRouter, HTTPException, status, Depends, Request
from collections import defaultdict, deque
from datetime import timedelta
import logging
import threading
import time

import mysql.connector

from app.schemas import (
    UserRegister, UserLogin, TokenResponse, DeviceTokenCreate, DeviceTokenRemove, MessageResponse
)
from app.security import hash_password, verify_password, create_access_token
from app.db import get_mysql_connection
from app.deps import get_current_active_user
from app.config import settings
from app.services.mongo_logging import log_activity

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/auth", tags=["Authentication"])

# Staff, authority and admin accounts are created by an admin (POST /admin/users)
SELF_REGISTER_ROLES = {"student", "faculty"}

# Failed login attempts per client + email in the last minute (in-memory, single API process)
_LOGIN_WINDOW_SECONDS = 60
_failed_logins: dict = defaultdict(deque)
_failed_logins_lock = threading.Lock()


def _recent_failures(key: str) -> int:
    with _failed_logins_lock:
        attempts = _failed_logins[key]
        cutoff = time.monotonic() - _LOGIN_WINDOW_SECONDS
        while attempts and attempts[0] < cutoff:
            attempts.popleft()
        count = len(attempts)
        if not attempts:
            del _failed_logins[key]
        return count


def _record_failure(key: str) -> None:
    with _failed_logins_lock:
        _failed_logins[key].append(time.monotonic())


def _clear_failures(key: str) -> None:
    with _failed_logins_lock:
        _failed_logins.pop(key, None)


@router.post("/register", response_model=MessageResponse, status_code=status.HTTP_201_CREATED)
def register(user_data: UserRegister):
    """Self-register a student or faculty account"""
    if user_data.role.value not in SELF_REGISTER_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Self-registration is limited to student and faculty accounts"
        )

    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Check if email or identifier already exists
        cursor.execute(
            "SELECT user_id FROM users WHERE email = %s OR identifier = %s",
            (user_data.email, user_data.identifier)
        )
        if cursor.fetchone():
            cursor.close()
            conn.close()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Email or identifier already registered"
            )

        # Get role_id
        cursor.execute("SELECT role_id FROM role WHERE role_name = %s", (user_data.role.value,))
        role_row = cursor.fetchone()
        if not role_row:
            cursor.close()
            conn.close()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid role"
            )

        # Hash password
        password_hash = hash_password(user_data.password)

        # Insert user
        cursor.execute(
            """INSERT INTO users (name, email, identifier, password_hash, role_id, status)
               VALUES (%s, %s, %s, %s, %s, %s)""",
            (user_data.name, user_data.email, user_data.identifier, password_hash, role_row["role_id"], "active")
        )
        conn.commit()

        cursor.close()
        conn.close()

        logger.info(f"New user registered: {user_data.email}")
        log_activity(None, "REGISTER", entity="user", details={"email": user_data.email, "role": user_data.role.value})
        return MessageResponse(message="User registered successfully")

    except HTTPException:
        raise
    except mysql.connector.IntegrityError:
        # Two registrations raced past the check above; the UNIQUE constraint caught the second
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Email or identifier already registered"
        )
    except Exception as e:
        logger.error(f"Registration error: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error during registration"
        )


@router.post("/login", response_model=TokenResponse)
def login(credentials: UserLogin, request: Request):
    """Login and receive JWT token"""
    client_ip = request.client.host if request.client else "unknown"
    limit_key = f"{client_ip}|{credentials.email.lower()}"
    if _recent_failures(limit_key) >= settings.LOGIN_RATE_LIMIT_PER_MINUTE:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many failed login attempts. Try again in a minute.",
            headers={"Retry-After": str(_LOGIN_WINDOW_SECONDS)}
        )

    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        # Fetch user
        cursor.execute(
            """SELECT u.user_id, u.name, u.email, u.identifier, u.password_hash, u.status, r.role_name as role
               FROM users u
               JOIN role r ON u.role_id = r.role_id
               WHERE u.email = %s""",
            (credentials.email,)
        )
        user = cursor.fetchone()

        cursor.close()
        conn.close()

        if not user or not verify_password(credentials.password, user["password_hash"]):
            _record_failure(limit_key)
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Incorrect email or password"
            )

        _clear_failures(limit_key)

        # Check if user is active
        if user["status"] != "active":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="User account is inactive"
            )

        # Create access token
        token_data = {
            "user_id": user["user_id"],
            "email": user["email"],
            "role": user["role"],
            "identifier": user["identifier"],
            "name": user["name"]
        }
        access_token = create_access_token(
            data=token_data,
            expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
        )

        logger.info(f"User logged in: {user['email']}")

        log_activity(
            user["user_id"],
            "LOGIN",
            entity="user",
            entity_id=user["user_id"],
            details={"email": user["email"], "role": user["role"]}
        )

        return TokenResponse(
            access_token=access_token,
            token_type="bearer",
            user={
                "user_id": user["user_id"],
                "name": user["name"],
                "email": user["email"],
                "identifier": user["identifier"],
                "role": user["role"]
            }
        )

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Login error: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error during login"
        )


@router.get("/me")
def get_current_user_info(current_user: dict = Depends(get_current_active_user)):
    """Get current user information"""
    return current_user


@router.post("/device-token", response_model=MessageResponse)
def register_device_token(
    token_data: DeviceTokenCreate,
    current_user: dict = Depends(get_current_active_user)
):
    """Register or update device token for push notifications"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor()

        # A token identifies a device. If another account logged in on this device earlier,
        # that account must stop receiving its pushes here.
        cursor.execute(
            "DELETE FROM device_token WHERE token = %s AND user_id <> %s",
            (token_data.token, current_user["user_id"])
        )

        # Insert or update device token
        cursor.execute(
            """INSERT INTO device_token (user_id, token, platform, updated_at)
               VALUES (%s, %s, %s, NOW())
               ON DUPLICATE KEY UPDATE platform = VALUES(platform), updated_at = NOW()""",
            (current_user["user_id"], token_data.token, token_data.platform)
        )
        conn.commit()

        cursor.close()
        conn.close()

        return MessageResponse(message="Device token registered successfully")

    except Exception as e:
        logger.error(f"Error registering device token: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error registering device token"
        )


@router.delete("/device-token", response_model=MessageResponse)
def remove_device_token(
    token_data: DeviceTokenRemove,
    current_user: dict = Depends(get_current_active_user)
):
    """Stop pushes to this device for the current user (called on logout)"""
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor()
        cursor.execute(
            "DELETE FROM device_token WHERE token = %s AND user_id = %s",
            (token_data.token, current_user["user_id"])
        )
        conn.commit()
        cursor.close()
        conn.close()
        return MessageResponse(message="Device token removed")

    except Exception as e:
        logger.error(f"Error removing device token: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error removing device token"
        )
