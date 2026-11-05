"""
Database connection management for MySQL and MongoDB
"""

import mysql.connector
from mysql.connector import pooling
from pymongo import MongoClient
from motor.motor_asyncio import AsyncIOMotorClient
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


def get_mysql_connection():
    """Get a connection from the pool"""
    pool = get_mysql_pool()
    return pool.get_connection()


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

        # NLP results indexes
        db[NLP_RESULTS].create_index("complaint_id")

        logger.info("MongoDB indexes created successfully")
    except Exception as e:
        logger.warning(f"Error creating MongoDB indexes: {e}")
