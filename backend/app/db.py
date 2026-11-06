"""
Database connection management for MySQL and MongoDB
"""

import mysql.connector
from mysql.connector import pooling
from pymongo import MongoClient
from motor.motor_asyncio import AsyncIOMotorClient
from contextvars import ContextVar
from typing import Optional
import logging

from app.config import settings

logger = logging.getLogger(__name__)

# MySQL connection pool
mysql_pool: Optional[pooling.MySQLConnectionPool] = None

# MongoDB clients
mongo_client: Optional[MongoClient] = None
mongo_async_client: Optional[AsyncIOMotorClient] = None


def get_mysql_pool():
    """Get or create MySQL connection pool"""
    global mysql_pool
    if mysql_pool is None:
        try:
            mysql_pool = pooling.MySQLConnectionPool(
                pool_name="campus_pool",
                pool_size=10,
                pool_reset_session=True,
                host=settings.MYSQL_HOST,
                port=settings.MYSQL_PORT,
                database=settings.MYSQL_DATABASE,
                user=settings.MYSQL_USER,
                password=settings.MYSQL_PASSWORD,
                autocommit=False,
            )
            logger.info("MySQL connection pool created successfully")
        except mysql.connector.Error as err:
            logger.error(f"Error creating MySQL pool: {err}")
            raise
    return mysql_pool


class _ManagedConnection:
    """Pooled connection whose close() is safe to call more than once."""

    def __init__(self, conn):
        self._conn = conn
        self._closed = False

    def __getattr__(self, name):
        return getattr(self._conn, name)

    def rollback(self):
        if not self._closed:
            self._conn.rollback()

    def close(self):
        if not self._closed:
            self._closed = True
            self._conn.close()


# Connections handed out during the current HTTP request (see ConnectionReleaseMiddleware)
_request_connections: ContextVar[Optional[list]] = ContextVar("request_connections", default=None)


def get_mysql_connection():
    """Get a connection from the pool. Inside a request it is always returned to the pool."""
    conn = _ManagedConnection(get_mysql_pool().get_connection())
    tracked = _request_connections.get()
    if tracked is not None:
        tracked.append(conn)
    return conn


class ConnectionReleaseMiddleware:
    """
    Return every connection a request opened to the pool, however the request ended.

    Handlers that raise HTTPException (403, 404, ...) skip their own conn.close(). Without this
    the pool of 10 runs out after 10 such responses and the whole API starts failing.
    """

    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        connections: list = []
        token = _request_connections.set(connections)
        try:
            await self.app(scope, receive, send)
        finally:
            _request_connections.reset(token)
            for conn in connections:
                try:
                    conn.close()  # the pool resets the session, which rolls back open transactions
                except Exception as e:
                    logger.warning(f"Error returning MySQL connection to pool: {e}")


def get_mongodb_client():
    """Get or create MongoDB client (synchronous)"""
    global mongo_client
    if mongo_client is None:
        try:
            mongo_client = MongoClient(settings.MONGODB_URI, serverSelectionTimeoutMS=1000)
            # Test connection
            mongo_client.server_info()
            logger.info("MongoDB connection established successfully")
        except Exception as e:
            logger.error(f"Error connecting to MongoDB: {e}")
            # Don't raise - MongoDB is optional for logging
            mongo_client = None
    return mongo_client


def get_mongodb_async_client():
    """Get or create MongoDB async client"""
    global mongo_async_client
    if mongo_async_client is None:
        try:
            mongo_async_client = AsyncIOMotorClient(settings.MONGODB_URI, serverSelectionTimeoutMS=1000)
            logger.info("MongoDB async client created successfully")
        except Exception as e:
            logger.error(f"Error creating MongoDB async client: {e}")
            mongo_async_client = None
    return mongo_async_client


def get_mongodb_database():
    """Get MongoDB database (synchronous)"""
    client = get_mongodb_client()
    if client is not None:
        return client[settings.MONGODB_DATABASE]
    return None


def get_mongodb_async_database():
    """Get MongoDB database (async)"""
    client = get_mongodb_async_client()
    if client is not None:
        return client[settings.MONGODB_DATABASE]
    return None


def close_mysql_pool():
    """Close MySQL connection pool"""
    global mysql_pool
    if mysql_pool:
        # Note: mysql.connector.pooling doesn't have a close_all method
        # Connections are closed when the pool object is destroyed
        mysql_pool = None
        logger.info("MySQL pool closed")


def close_mongodb_clients():
    """Close MongoDB clients"""
    global mongo_client, mongo_async_client
    if mongo_client:
        mongo_client.close()
        mongo_client = None
        logger.info("MongoDB client closed")
    if mongo_async_client:
        mongo_async_client.close()
        mongo_async_client = None
        logger.info("MongoDB async client closed")


# MongoDB Collection Names
ACTIVITY_LOGS = "activity_logs"
ATTACHMENT_METADATA = "attachment_metadata"
NOTIFICATION_LOG = "notification_log"
NLP_RESULTS = "nlp_results"


def ensure_mongodb_indexes():
    """Create indexes on MongoDB collections"""
    try:
        db = get_mongodb_database()
        if db is None:
            logger.warning("MongoDB not available, skipping index creation")
            return

        # Activity logs indexes
        db[ACTIVITY_LOGS].create_index("user_id")
        db[ACTIVITY_LOGS].create_index("ts")
        db[ACTIVITY_LOGS].create_index([("user_id", 1), ("ts", -1)])

        # Attachment metadata indexes
        db[ATTACHMENT_METADATA].create_index("complaint_id")
        db[ATTACHMENT_METADATA].create_index("uploaded_by")
        db[ATTACHMENT_METADATA].create_index([("complaint_id", 1), ("kind", 1)])

        # Notification log indexes
        db[NOTIFICATION_LOG].create_index("user_id")
        db[NOTIFICATION_LOG].create_index("complaint_id")
        db[NOTIFICATION_LOG].create_index("ts")
        db[NOTIFICATION_LOG].create_index([("user_id", 1), ("ts", -1)])
        db[NOTIFICATION_LOG].create_index("escalation_id", sparse=True)

        # NLP results indexes
        db[NLP_RESULTS].create_index("complaint_id")

        logger.info("MongoDB indexes created successfully")
    except Exception as e:
        logger.warning(f"Error creating MongoDB indexes: {e}")
