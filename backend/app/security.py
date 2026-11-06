"""
Security utilities: password hashing, JWT token generation, and authentication
"""

from datetime import datetime, timedelta, timezone
from typing import Optional, Dict, Any
from jose import JWTError, jwt
from passlib.context import CryptContext
from fastapi import HTTPException, status
import logging

from app.config import settings

logger = logging.getLogger(__name__)

# Password hashing context
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")


def hash_password(password: str) -> str:
    """Hash a password using bcrypt"""
    return pwd_context.hash(password)


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify a password against its hash"""
    return pwd_context.verify(plain_password, hashed_password)


def create_access_token(data: Dict[str, Any], expires_delta: Optional[timedelta] = None) -> str:
    """
    Create a JWT access token

    Args:
        data: Dictionary containing user information (user_id, role, etc.)
        expires_delta: Optional expiration time delta

    Returns:
        Encoded JWT token
    """
    to_encode = data.copy()

    now = datetime.now(timezone.utc)
    if expires_delta:
        expire = now + expires_delta
    else:
        expire = now + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)

    to_encode.update({"exp": expire, "iat": now})

    encoded_jwt = jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)
    return encoded_jwt


def decode_access_token(token: str) -> Dict[str, Any]:
    """
    Decode and verify a JWT token

    Args:
        token: JWT token string

    Returns:
        Dictionary containing token payload

    Raises:
        HTTPException: If token is invalid or expired
    """
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        return payload
    except JWTError as e:
        logger.warning(f"JWT decode error: {e}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Could not validate credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )


def validate_file_upload(filename: str, content: bytes) -> tuple[bool, Optional[str]]:
    """
    Validate uploaded file

    Args:
        filename: Original filename
        content: File content bytes

    Returns:
        Tuple of (is_valid, error_message)
    """
    # Check file extension
    if '.' not in filename:
        return False, "File has no extension"

    ext = filename.rsplit('.', 1)[1].lower()
    if ext not in settings.ALLOWED_EXTENSIONS:
        return False, f"File type .{ext} not allowed. Allowed types: {', '.join(settings.ALLOWED_EXTENSIONS)}"

    # Check file size
    size_mb = len(content) / (1024 * 1024)
    if size_mb > settings.MAX_UPLOAD_SIZE_MB:
        return False, f"File size {size_mb:.2f}MB exceeds maximum {settings.MAX_UPLOAD_SIZE_MB}MB"

    # Basic MIME type validation (check magic bytes)
    if ext in ['jpg', 'jpeg']:
        if not content.startswith(b'\xff\xd8\xff'):
            return False, "File content does not match JPEG format"
    elif ext == 'png':
        if not content.startswith(b'\x89PNG'):
            return False, "File content does not match PNG format"

    return True, None


def sanitize_filename(filename: str) -> str:
    """
    Sanitize filename to prevent path traversal attacks

    Args:
        filename: Original filename

    Returns:
        Sanitized filename
    """
    # Remove path components
    filename = filename.split('/')[-1].split('\\')[-1]

    # Remove potentially dangerous characters
    allowed_chars = set('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._- ')
    filename = ''.join(c for c in filename if c in allowed_chars)

    # Limit length
    if len(filename) > 255:
        name, ext = filename.rsplit('.', 1)
        filename = name[:250] + '.' + ext

    return filename


# Role-based access control
class Role:
    """User role constants"""
    STUDENT = "student"
    FACULTY = "faculty"
    MAINTENANCE_STAFF = "maintenance_staff"
    AUTHORITY = "authority"
    ADMIN = "admin"


def check_role_permission(user_role: str, allowed_roles: list[str]) -> bool:
    """
    Check if user role has permission

    Args:
        user_role: User's role
        allowed_roles: List of allowed roles

    Returns:
        True if user has permission, False otherwise
    """
    return user_role in allowed_roles
