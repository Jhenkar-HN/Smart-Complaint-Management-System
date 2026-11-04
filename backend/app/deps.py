"""
FastAPI dependency injection for authentication and authorization
"""

from fastapi import Depends, HTTPException, status, Request
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from typing import Optional, List
import logging

from app.security import decode_access_token, check_role_permission, Role
from app.db import get_mysql_connection

logger = logging.getLogger(__name__)

security = HTTPBearer()


def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)) -> dict:
    """
    Get current authenticated user from JWT token

    Returns:
        Dictionary with user information: {user_id, email, role, identifier}
    """
    token = credentials.credentials
    payload = decode_access_token(token)

    user_id = payload.get("user_id")
    if user_id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication credentials",
        )

    # Return user info from token payload
    return {
        "user_id": user_id,
        "email": payload.get("email"),
        "role": payload.get("role"),
        "identifier": payload.get("identifier"),
        "name": payload.get("name"),
    }


def get_current_active_user(current_user: dict = Depends(get_current_user)) -> dict:
    """
    Get current active user (validates user still exists and is active)

    Returns:
        Dictionary with user information
    """
    try:
        conn = get_mysql_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute(
            """SELECT u.user_id, u.name, u.email, u.identifier, u.status, r.role_name as role
               FROM users u
               JOIN role r ON u.role_id = r.role_id
               WHERE u.user_id = %s""",
            (current_user["user_id"],)
        )
        user = cursor.fetchone()

        cursor.close()
        conn.close()

        if not user:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="User not found",
            )

        if user["status"] != "active":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="User account is inactive",
            )

        return user

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error fetching user: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Error validating user",
        )


class RoleChecker:
    """Dependency class to check if user has required role"""

    def __init__(self, allowed_roles: List[str]):
        self.allowed_roles = allowed_roles

    def __call__(self, current_user: dict = Depends(get_current_active_user)) -> dict:
        """
        Check if current user has one of the allowed roles

        Args:
            current_user: Current authenticated user

        Returns:
            User dictionary if authorized

        Raises:
            HTTPException: If user doesn't have required role
        """
        if not check_role_permission(current_user["role"], self.allowed_roles):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Insufficient permissions. Required roles: {', '.join(self.allowed_roles)}",
            )
        return current_user


# Commonly used role checkers
require_student = RoleChecker([Role.STUDENT, Role.FACULTY, Role.AUTHORITY, Role.ADMIN])
require_faculty = RoleChecker([Role.FACULTY, Role.AUTHORITY, Role.ADMIN])
require_staff = RoleChecker([Role.MAINTENANCE_STAFF, Role.AUTHORITY, Role.ADMIN])
require_authority = RoleChecker([Role.AUTHORITY, Role.ADMIN])
require_admin = RoleChecker([Role.ADMIN])


def get_optional_user(request: Request) -> Optional[dict]:
    """
    Get current user if authenticated, None otherwise (for optional authentication)

    Args:
        request: FastAPI request object

    Returns:
        User dictionary if authenticated, None otherwise
    """
    try:
        auth_header = request.headers.get("Authorization")
        if not auth_header or not auth_header.startswith("Bearer "):
            return None

        token = auth_header.split(" ")[1]
        payload = decode_access_token(token)

        user_id = payload.get("user_id")
        if user_id is None:
            return None

        return {
            "user_id": user_id,
            "email": payload.get("email"),
            "role": payload.get("role"),
            "identifier": payload.get("identifier"),
            "name": payload.get("name"),
        }
    except Exception:
        return None
