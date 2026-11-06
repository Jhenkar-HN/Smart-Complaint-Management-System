"""
Main FastAPI application
"""

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from contextlib import asynccontextmanager
import asyncio
import logging
import sys
import os

from app.config import settings
from app.db import (
    get_mysql_pool, get_mongodb_client, close_mysql_pool,
    close_mongodb_clients, ensure_mongodb_indexes, ConnectionReleaseMiddleware
)
from app.routers import auth, campus, complaints, analytics, nlp, notifications, admin, files
from app.services.notifier import dispatch_pending_escalations, get_notifier

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s',
    handlers=[
        logging.StreamHandler(sys.stdout),
        logging.FileHandler('app.log')
    ]
)

logger = logging.getLogger(__name__)


async def _escalation_notification_loop():
    """The MySQL event escalates complaints but cannot call FCM, so poll for new escalations."""
    while True:
        await asyncio.sleep(settings.ESCALATION_POLL_SECONDS)
        try:
            await asyncio.to_thread(dispatch_pending_escalations)
        except Exception as e:
            logger.warning(f"Escalation notification check failed: {e}")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Startup and shutdown events"""
    # Startup
    logger.info("Starting Smart Campus Complaint Management API")

    # Initialize database connections
    try:
        get_mysql_pool()
        logger.info("MySQL connection pool initialized")
    except Exception as e:
        logger.error(f"Failed to initialize MySQL: {e}")
        sys.exit(1)

    try:
        get_mongodb_client()
        ensure_mongodb_indexes()
        logger.info("MongoDB initialized")
    except Exception as e:
        logger.warning(f"MongoDB initialization failed (optional): {e}")

    # Ensure upload directory exists
    os.makedirs(settings.UPLOAD_DIR, exist_ok=True)
    logger.info(f"Upload directory: {settings.UPLOAD_DIR}")

    logger.info(f"Push channel: {get_notifier().name}")
    escalation_task = asyncio.create_task(_escalation_notification_loop())

    yield

    # Shutdown
    logger.info("Shutting down API")
    escalation_task.cancel()
    close_mysql_pool()
    close_mongodb_clients()


# Create FastAPI app
app = FastAPI(
    title="Smart Campus Complaint Management API",
    description="REST API for RV College of Engineering Campus Complaint Management System",
    version="1.0.0",
    lifespan=lifespan
)

# Configure CORS (allow localhost and 127.0.0.1 on any port for Flutter web, plus emulator)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1|10\.0\.2\.2)(:\d+)?$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.add_middleware(ConnectionReleaseMiddleware)


# Global exception handler
@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    """Handle uncaught exceptions"""
    logger.error(f"Unhandled exception: {exc}", exc_info=True)
    return JSONResponse(
        status_code=500,
        content={"detail": "Internal server error"}
    )


# Include routers
app.include_router(auth.router)
app.include_router(campus.router)
app.include_router(complaints.router)
app.include_router(analytics.router)
app.include_router(nlp.router)
app.include_router(notifications.router)
app.include_router(admin.router)
# Photos are served through an authorized route, not a public static mount
app.include_router(files.router)


@app.get("/")
def read_root():
    """API root endpoint"""
    return {
        "name": "Smart Campus Complaint Management API",
        "version": "1.0.0",
        "status": "running",
        "docs": "/docs",
        "redoc": "/redoc"
    }


@app.get("/health")
def health_check():
    """Health check endpoint"""
    health_status = {
        "status": "healthy",
        "mysql": False,
        "mongodb": False,
        "push": get_notifier().name
    }

    # Check MySQL
    try:
        from app.db import get_mysql_connection
        conn = get_mysql_connection()
        conn.close()
        health_status["mysql"] = True
    except Exception as e:
        logger.error(f"MySQL health check failed: {e}")

    # Check MongoDB
    try:
        from app.db import get_mongodb_client
        client = get_mongodb_client()
        if client is not None:
            client.server_info()
            health_status["mongodb"] = True
    except Exception as e:
        logger.warning(f"MongoDB health check failed: {e}")

    # Overall health
    if not health_status["mysql"]:
        health_status["status"] = "unhealthy"
        return JSONResponse(status_code=503, content=health_status)

    return health_status


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "app.main:app",
        host=settings.API_HOST,
        port=settings.API_PORT,
        reload=True,
        log_level="info"
    )
