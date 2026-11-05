"""
Application configuration management
"""

from pydantic_settings import BaseSettings
from typing import List, Optional


class Settings(BaseSettings):
    # Database Configuration
    MYSQL_HOST: str = "localhost"
    MYSQL_PORT: int = 3306
    MYSQL_DATABASE: str = "campus_complaint_db"
    MYSQL_USER: str = "app_user"
    MYSQL_PASSWORD: str = "app_password_change_me"
    MYSQL_ROOT_PASSWORD: Optional[str] = None

    MONGODB_URI: str = "mongodb://localhost:27017"
    MONGODB_DATABASE: str = "campus_complaint_logs"

    # API Configuration
    API_HOST: str = "0.0.0.0"
    API_PORT: int = 8000
    SECRET_KEY: str = "your-secret-key-change-me-to-something-random-and-long"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440

    # Upload Configuration
    UPLOAD_DIR: str = "uploads"
    MAX_UPLOAD_SIZE_MB: int = 10
    ALLOWED_EXTENSIONS: List[str] = ["jpg", "jpeg", "png"]

    # NLP Configuration
    NLP_ENABLED: bool = True
    NLP_MODEL_PATH: str = "nlp/models"

    # Firebase Configuration (optional)
    FIREBASE_CREDENTIALS_PATH: Optional[str] = None

    # CORS Configuration
    CORS_ORIGINS: List[str] = ["http://localhost:3000", "http://10.0.2.2:8000"]

    # Rate Limiting
    LOGIN_RATE_LIMIT_PER_MINUTE: int = 5

    class Config:
        env_file = ".env"
        case_sensitive = True
        extra = "ignore"


settings = Settings()
