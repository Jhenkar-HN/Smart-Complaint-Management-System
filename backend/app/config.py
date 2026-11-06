"""
Application configuration management
"""

import json
from pathlib import Path
from typing import Annotated, List, Optional

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, NoDecode

BACKEND_DIR = Path(__file__).resolve().parent.parent
PROJECT_ROOT = BACKEND_DIR.parent


def _parse_list(value):
    """Accept both JSON (["a","b"]) and the comma-separated form used in .env.example."""
    if isinstance(value, str):
        text = value.strip()
        if text.startswith("["):
            return json.loads(text)
        return [item.strip() for item in text.split(",") if item.strip()]
    return value


class Settings(BaseSettings):
    # Database Configuration
    MYSQL_HOST: str = "localhost"
    MYSQL_PORT: int = 3306
    MYSQL_DATABASE: str = "campus_complaint_db"
    MYSQL_USER: str = "app_user"
    MYSQL_PASSWORD: str = ""
    MYSQL_ROOT_PASSWORD: Optional[str] = None

    MONGODB_URI: str = "mongodb://localhost:27017"
    MONGODB_DATABASE: str = "campus_complaint_logs"

    # API Configuration
    API_HOST: str = "0.0.0.0"
    API_PORT: int = 8000
    SECRET_KEY: str = Field(default="", validate_default=True)
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440

    # Upload Configuration
    UPLOAD_DIR: str = "uploads"
    MAX_UPLOAD_SIZE_MB: int = 10
    ALLOWED_EXTENSIONS: Annotated[List[str], NoDecode] = ["jpg", "jpeg", "png"]

    # NLP Configuration
    NLP_ENABLED: bool = True
    NLP_MODEL_PATH: str = "nlp/models"

    # Firebase Configuration (optional)
    FIREBASE_CREDENTIALS_PATH: Optional[str] = None
    # How often the API checks for escalations created by the MySQL event, to notify authorities
    ESCALATION_POLL_SECONDS: int = 60

    # CORS Configuration
    CORS_ORIGINS: Annotated[List[str], NoDecode] = ["http://localhost:3000", "http://10.0.2.2:8000"]

    # Rate Limiting: failed login attempts allowed per client + email per minute
    LOGIN_RATE_LIMIT_PER_MINUTE: int = 5

    @field_validator("ALLOWED_EXTENSIONS", "CORS_ORIGINS", mode="before")
    @classmethod
    def _split_lists(cls, value):
        return _parse_list(value)

    @field_validator("SECRET_KEY")
    @classmethod
    def _require_real_secret(cls, value: str) -> str:
        # Refuse to start rather than sign tokens with an empty or placeholder key
        if len(value) < 32 or value.startswith("your_"):
            raise ValueError(
                "SECRET_KEY must be set in .env to a random string of at least 32 characters. "
                "Generate one with: python -c \"import secrets; print(secrets.token_urlsafe(48))\""
            )
        return value

    @field_validator("UPLOAD_DIR")
    @classmethod
    def _absolute_upload_dir(cls, value: str) -> str:
        # Anchor to backend/ so photos land in one place whatever the working directory is
        path = Path(value)
        return str(path if path.is_absolute() else BACKEND_DIR / path)

    class Config:
        env_file = (str(PROJECT_ROOT / ".env"), ".env")
        case_sensitive = True
        extra = "ignore"


settings = Settings()
