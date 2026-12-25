"""
Verify MySQL connection and confirm event_scheduler is ON (enable if not)
"""
import mysql.connector
import os
import sys
from dotenv import load_dotenv

load_dotenv(".env")
load_dotenv(os.path.join(os.path.dirname(__file__), "..", ".env"))

host = os.getenv("MYSQL_HOST", "localhost")
port = int(os.getenv("MYSQL_PORT", 3306))
root_pass = os.getenv("MYSQL_ROOT_PASSWORD", "")
database = os.getenv("MYSQL_DATABASE", "campus_complaint_db")

try:
    conn = mysql.connector.connect(
        host=host,
        port=port,
        user="root",
        password=root_pass,
        database=database
    )
    cursor = conn.cursor(dictionary=True)
    cursor.execute("SHOW VARIABLES LIKE 'event_scheduler'")
    row = cursor.fetchone()
    current_status = row["Value"].upper() if row else "OFF"

    if current_status != "ON":
        cursor.execute("SET GLOBAL event_scheduler = ON")
        try:
            cursor.execute("SET PERSIST event_scheduler = ON")
        except Exception:
            pass
        print("[OK] MySQL Event Scheduler was OFF; turned ON.")
    else:
        print("[OK] MySQL is running and Event Scheduler is ON.")

    conn.close()
    sys.exit(0)
except Exception as e:
    print(f"[!] MySQL check failed: {e}", file=sys.stderr)
    sys.exit(1)

