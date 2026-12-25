"""
MongoDB helper used by reset_demo.ps1, backup.ps1 and restore.ps1.

    python scripts/mongo_tools.py clear
    python scripts/mongo_tools.py count
    python scripts/mongo_tools.py show [complaint_id]   (newest documents, for a demo)
    python scripts/mongo_tools.py export <folder>
    python scripts/mongo_tools.py import <folder>

Export writes one Extended JSON file per collection, so ObjectIds and dates restore exactly.
"""

import os
import sys

from bson import json_util
from dotenv import load_dotenv
from pymongo import MongoClient

load_dotenv(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".env"))

COLLECTIONS = ["activity_logs", "attachment_metadata", "notification_log", "nlp_results"]


def get_database():
    client = MongoClient(os.getenv("MONGODB_URI", "mongodb://localhost:27017"), serverSelectionTimeoutMS=3000)
    client.server_info()  # fail now with a clear error if MongoDB is not running
    return client[os.getenv("MONGODB_DATABASE", "campus_complaint_logs")]


def clear(db):
    # delete_many, not drop: this keeps the indexes
    for name in COLLECTIONS:
        print(f"  {name}: deleted {db[name].delete_many({}).deleted_count} documents")


def count(db):
    for name in COLLECTIONS:
        print(f"  {name}: {db[name].count_documents({})} documents")


def show(db, complaint_id=None, latest=2):
    """Print each collection's count and its newest documents (optionally for one complaint)."""
    query = {"complaint_id": complaint_id} if complaint_id is not None else {}
    for name in COLLECTIONS:
        q = query if not (complaint_id is not None and name == "activity_logs") else {"entity_id": complaint_id}
        docs = list(db[name].find(q, {"_id": 0}).sort("_id", -1).limit(latest))
        print(f"\n=== {name}: {db[name].count_documents(q)} documents ===")
        for d in docs:
            print(json_util.dumps(d, indent=2, default=str))


def export_all(db, folder):
    os.makedirs(folder, exist_ok=True)
    for name in COLLECTIONS:
        docs = list(db[name].find())
        with open(os.path.join(folder, f"{name}.json"), "w", encoding="utf-8") as f:
            f.write(json_util.dumps(docs, json_options=json_util.CANONICAL_JSON_OPTIONS))
        print(f"  {name}: exported {len(docs)} documents")


def import_all(db, folder):
    for name in COLLECTIONS:
        path = os.path.join(folder, f"{name}.json")
        if not os.path.exists(path):
            print(f"  {name}: no file in backup, left unchanged")
            continue
        with open(path, encoding="utf-8") as f:
            docs = json_util.loads(f.read())
        db[name].delete_many({})
        if docs:
            db[name].insert_many(docs)
        print(f"  {name}: restored {len(docs)} documents")


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    needs_folder = command in ("export", "import")
    if command not in ("clear", "count", "show", "export", "import") or (needs_folder and len(sys.argv) < 3):
        print(__doc__)
        return 2

    try:
        db = get_database()
    except Exception as e:
        print(f"[!] Could not connect to MongoDB: {e}", file=sys.stderr)
        return 1

    if command == "clear":
        clear(db)
    elif command == "count":
        count(db)
    elif command == "show":
        show(db, int(sys.argv[2]) if len(sys.argv) > 2 else None)
    elif command == "export":
        export_all(db, sys.argv[2])
    else:
        import_all(db, sys.argv[2])
    return 0


if __name__ == "__main__":
    sys.exit(main())
