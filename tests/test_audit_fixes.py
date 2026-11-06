"""
Regression tests for problems found in the independent audit.
Each test failed (or would have failed) against the code as it was before the fix.
"""

import os
import sys
import uuid

import mysql.connector
import pytest
from dotenv import load_dotenv
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend")))

from app.config import Settings, settings
from app.main import app

load_dotenv(os.path.join(os.path.dirname(__file__), "..", ".env"))

client = TestClient(app)
PASSWORD = "password123"
VALID_SECRET = "x" * 40
JPEG = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x01\x00`\x00`\x00\x00\xff\xd9"


def login(email):
    res = client.post("/auth/login", json={"email": email, "password": PASSWORD})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}, res.json()["user"]["user_id"]


@pytest.fixture(scope="module")
def users():
    return {
        name: login(email) for name, email in {
            "student": "rahul.k@rvce.edu.in",
            "student2": "sneha.a@rvce.edu.in",
            "faculty": "ankit.verma@rvce.edu.in",
            "staff": "ramesh.m@rvce.edu.in",
            "staff2": "suresh.m@rvce.edu.in",
            "authority": "hod.cse@rvce.edu.in",
            "admin": "admin@rvce.edu.in",
        }.items()
    }


@pytest.fixture()
def root_db():
    conn = mysql.connector.connect(
        host=os.environ.get("MYSQL_HOST", "localhost"),
        user="root",
        password=os.environ.get("MYSQL_ROOT_PASSWORD", ""),
        database=os.environ.get("MYSQL_DATABASE", "campus_complaint_db"),
        autocommit=True,
    )
    cursor = conn.cursor(dictionary=True)
    yield cursor
    cursor.close()
    conn.close()


def classroom_id(root_db):
    root_db.execute("SELECT room_id FROM room WHERE type = 'classroom' ORDER BY room_id LIMIT 1")
    return root_db.fetchone()["room_id"]


def new_complaint(users, root_db, reporter="student"):
    res = client.post("/complaints", json={
        "room_id": classroom_id(root_db),
        "category": "electrical",
        "description": "Audit regression test complaint",
        "priority": "low",
    }, headers=users[reporter][0])
    assert res.status_code == 201, res.text
    return res.json()["complaint_id"]


def assigned_complaint(users, root_db, staff="staff"):
    cid = new_complaint(users, root_db)
    res = client.post(f"/complaints/{cid}/assign",
                      json={"staff_id": users[staff][1], "remarks": "first assignment"},
                      headers=users["authority"][0])
    assert res.status_code == 200, res.text
    return cid


def history(root_db, cid):
    root_db.execute(
        "SELECT old_status, new_status, changed_by, remarks FROM status_history "
        "WHERE complaint_id = %s ORDER BY history_id", (cid,))
    return root_db.fetchall()


# --- Registration and accounts ---

@pytest.mark.parametrize("role", ["admin", "authority", "maintenance_staff"])
def test_registration_cannot_grant_privileged_role(role):
    tag = uuid.uuid4().hex[:8]
    res = client.post("/auth/register", json={
        "name": "Attacker", "email": f"attacker.{tag}@example.com",
        "identifier": f"ATT-{tag}", "password": "attackerpass", "role": role,
    })
    assert res.status_code == 403


def test_student_registration_still_works_and_admin_can_create_staff(users, root_db):
    tag = uuid.uuid4().hex[:8]
    student_email = f"new.student.{tag}@example.com"
    staff_email = f"new.staff.{tag}@example.com"
    try:
        res = client.post("/auth/register", json={
            "name": "New Student", "email": student_email,
            "identifier": f"NS-{tag}", "password": "studentpass", "role": "student",
        })
        assert res.status_code == 201

        payload = {
            "name": "New Staff", "email": staff_email,
            "identifier": f"NSF-{tag}", "password": "staffpass1", "role": "maintenance_staff",
        }
        assert client.post("/admin/users", json=payload, headers=users["student"][0]).status_code == 403
        assert client.post("/admin/users", json=payload, headers=users["authority"][0]).status_code == 403
        assert client.post("/admin/users", json=payload, headers=users["admin"][0]).status_code == 201

        login_res = client.post("/auth/login", json={"email": staff_email, "password": "staffpass1"})
        assert login_res.json()["user"]["role"] == "maintenance_staff"
    finally:
        root_db.execute("DELETE FROM audit_log WHERE entity = 'user' AND action = 'CREATE_USER'")
        root_db.execute("DELETE FROM users WHERE email IN (%s, %s)", (student_email, staff_email))


def test_admin_cannot_deactivate_self(users):
    headers, admin_id = users["admin"]
    res = client.patch(f"/admin/users/{admin_id}/status", json={"status": "inactive"}, headers=headers)
    assert res.status_code == 400


# --- Complaint status authorization ---

@pytest.mark.parametrize("actor", ["student", "student2", "faculty"])
def test_reporters_cannot_change_status(users, root_db, actor):
    cid = assigned_complaint(users, root_db)
    res = client.patch(f"/complaints/{cid}/status",
                       json={"status": "in_progress", "remarks": "not my job"},
                       headers=users[actor][0])
    assert res.status_code == 403
    root_db.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert root_db.fetchone()["status"] == "assigned"


def test_unassigned_staff_cannot_change_status(users, root_db):
    cid = assigned_complaint(users, root_db, staff="staff")
    res = client.patch(f"/complaints/{cid}/status", json={"status": "in_progress"},
                       headers=users["staff2"][0])
    assert res.status_code == 403


@pytest.mark.parametrize("target", ["closed", "reopened", "assigned", "registered"])
def test_status_route_cannot_bypass_assign_or_feedback(users, root_db, target):
    cid = assigned_complaint(users, root_db)
    for status in ("in_progress", "resolved"):
        assert client.patch(f"/complaints/{cid}/status", json={"status": status},
                            headers=users["staff"][0]).status_code == 200

    for actor in ("staff", "authority", "admin"):
        res = client.patch(f"/complaints/{cid}/status", json={"status": target}, headers=users[actor][0])
        assert res.status_code == 400, f"{actor} -> {target}: {res.text}"

    root_db.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert root_db.fetchone()["status"] == "resolved"


def test_invalid_transition_returns_rule_text_not_sql_error(users, root_db):
    cid = assigned_complaint(users, root_db)
    res = client.patch(f"/complaints/{cid}/status", json={"status": "resolved"}, headers=users["staff"][0])
    assert res.status_code == 400
    assert res.json()["detail"] == "Invalid transition from assigned to resolved"


# --- Status history integrity ---

def test_history_records_the_real_actor_and_remarks(users, root_db):
    cid = assigned_complaint(users, root_db)
    client.patch(f"/complaints/{cid}/status", json={"status": "in_progress", "remarks": "on my way"},
                 headers=users["staff"][0])

    rows = history(root_db, cid)
    assert rows[0]["changed_by"] == users["student"][1]
    assert (rows[1]["new_status"], rows[1]["changed_by"], rows[1]["remarks"]) == \
        ("assigned", users["authority"][1], "first assignment")
    assert (rows[2]["new_status"], rows[2]["changed_by"], rows[2]["remarks"]) == \
        ("in_progress", users["staff"][1], "on my way")


def test_repeating_a_status_cannot_rewrite_history(users, root_db):
    cid = assigned_complaint(users, root_db)
    headers = users["staff"][0]
    client.patch(f"/complaints/{cid}/status", json={"status": "in_progress", "remarks": "original"}, headers=headers)

    res = client.patch(f"/complaints/{cid}/status", json={"status": "in_progress", "remarks": "OVERWRITE"}, headers=headers)
    assert res.status_code == 400
    assert history(root_db, cid)[-1]["remarks"] == "original"


def test_feedback_records_reporter_as_actor(users, root_db):
    cid = assigned_complaint(users, root_db)
    for status in ("in_progress", "resolved"):
        client.patch(f"/complaints/{cid}/status", json={"status": status}, headers=users["staff"][0])

    res = client.post(f"/complaints/{cid}/feedback", json={"rating": 2, "comment": "still broken", "accept": False},
                      headers=users["student"][0])
    assert res.status_code == 200
    last = history(root_db, cid)[-1]
    assert (last["new_status"], last["changed_by"], last["remarks"]) == ("reopened", users["student"][1], "still broken")


def test_reassign_from_in_progress_and_from_assigned(users, root_db):
    cid = assigned_complaint(users, root_db, staff="staff")

    # assigned -> assigned: no status change, but it must still appear in the audit trail
    res = client.post(f"/complaints/{cid}/assign", json={"staff_id": users["staff2"][1], "remarks": "swap"},
                      headers=users["authority"][0])
    assert res.status_code == 200, res.text
    last = history(root_db, cid)[-1]
    assert (last["old_status"], last["new_status"], last["remarks"]) == ("assigned", "assigned", "swap")

    # in_progress -> assigned
    client.patch(f"/complaints/{cid}/status", json={"status": "in_progress"}, headers=users["staff2"][0])
    res = client.post(f"/complaints/{cid}/assign", json={"staff_id": users["staff"][1], "remarks": "back"},
                      headers=users["admin"][0])
    assert res.status_code == 200, res.text
    root_db.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert root_db.fetchone()["status"] == "assigned"
    root_db.execute("SELECT COUNT(*) AS n FROM assignment WHERE complaint_id = %s AND is_active = TRUE", (cid,))
    assert root_db.fetchone()["n"] == 1


# --- Read access ---

def test_unrelated_faculty_cannot_read_complaint(users, root_db):
    cid = new_complaint(users, root_db)
    assert client.get(f"/complaints/{cid}", headers=users["faculty"][0]).status_code == 403


def test_faculty_incharge_can_read_room_complaint(users, root_db):
    root_db.execute("SELECT room_id FROM room WHERE incharge_id = %s LIMIT 1", (users["faculty"][1],))
    room = root_db.fetchone()
    assert room, "seed data gives every first-six faculty a lab"
    res = client.post("/complaints", json={"room_id": room["room_id"], "category": "equipment",
                                           "description": "Lab complaint visible to in-charge", "priority": "low"},
                      headers=users["student"][0])
    assert client.get(f"/complaints/{res.json()['complaint_id']}", headers=users["faculty"][0]).status_code == 200


# --- Photos ---

def upload(cid, headers, path="photos", **params):
    return client.post(f"/complaints/{cid}/{path}", params=params,
                       files={"file": ("photo.jpg", JPEG, "image/jpeg")}, headers=headers)


def test_upload_requires_access_to_the_complaint(users, root_db):
    cid = assigned_complaint(users, root_db)
    assert upload(cid, users["student2"][0]).status_code == 403
    assert upload(cid, users["student2"][0], path="completion-photo").status_code == 403
    assert upload(99999999, users["student"][0]).status_code == 404
    assert upload(cid, users["student"][0], photo_type="<script>").status_code == 400


def test_completion_photo_is_limited_to_assigned_staff_and_authority(users, root_db):
    cid = assigned_complaint(users, root_db, staff="staff")
    assert upload(cid, users["student"][0], path="completion-photo").status_code == 403
    assert upload(cid, users["student"][0], photo_type="completion").status_code == 403
    assert upload(cid, users["staff2"][0], path="completion-photo").status_code == 403
    assert upload(cid, users["staff"][0], path="completion-photo").status_code == 200
    assert upload(cid, users["authority"][0], path="completion-photo").status_code == 200


def test_photos_are_served_only_to_authorized_users(users, root_db):
    cid = new_complaint(users, root_db)
    assert upload(cid, users["student"][0]).status_code == 200

    photo = client.get(f"/complaints/{cid}", headers=users["student"][0]).json()["photos"][0]
    assert "storage_path" not in photo
    assert photo["file_path"].startswith("uploads/")

    url = "/" + photo["file_path"]
    assert client.get(url).status_code in (401, 403)
    assert client.get(url, headers=users["student2"][0]).status_code == 403

    res = client.get(url, headers=users["student"][0])
    assert res.status_code == 200
    assert res.content == JPEG
    assert res.headers["content-type"] == "image/jpeg"
    assert res.headers["x-content-type-options"] == "nosniff"
    assert client.get(url, headers=users["authority"][0]).status_code == 200


@pytest.mark.parametrize("name", ["attachments_metadata.json", "..%2f..%2f.env", "evil.html"])
def test_non_photo_files_are_not_served(users, name):
    assert client.get(f"/uploads/{name}", headers=users["admin"][0]).status_code == 404
    assert client.get(f"/uploads/{name}").status_code in (401, 403, 404)


# --- Reliability ---

def test_denied_requests_do_not_exhaust_connection_pool(users, root_db):
    cid = new_complaint(users, root_db)
    for _ in range(30):  # pool size is 10
        assert client.get(f"/complaints/{cid}", headers=users["student2"][0]).status_code == 403
        assert client.post(f"/complaints/{cid}/feedback", json={"rating": 5, "accept": True},
                           headers=users["student2"][0]).status_code == 403
        assert client.get("/complaints/99999999", headers=users["student"][0]).status_code == 404
    assert client.get("/health").json()["mysql"] is True
    assert client.post("/auth/login", json={"email": "rahul.k@rvce.edu.in", "password": PASSWORD}).status_code == 200


# --- Input handling ---

@pytest.mark.parametrize("patch, expected", [
    ({"priority": "urgent"}, 422),
    ({"category": "magic"}, 422),
    ({"room_id": 99999999}, 400),
    ({"room_id": "abc"}, 422),
    ({"description": "x" * 2001}, 422),
    ({"description": "x"}, 422),
    ({"asset_id": 99999999}, 400),
])
def test_bad_complaint_input_is_a_client_error_without_sql_details(users, root_db, patch, expected):
    body = {"room_id": classroom_id(root_db), "category": "electrical",
            "description": "Valid description text", "priority": "low", **patch}
    res = client.post("/complaints", json=body, headers=users["student"][0])
    assert res.status_code == expected, res.text
    for leak in ("1452", "1265", "1406", "CONSTRAINT", "campus_complaint_db"):
        assert leak not in res.text


def test_missing_room_id_is_rejected(users):
    res = client.post("/complaints", json={"category": "electrical", "description": "No room given"},
                      headers=users["student"][0])
    assert res.status_code == 422


# --- Login rate limit ---

def test_failed_logins_are_rate_limited_per_email():
    email = f"rate.limit.{uuid.uuid4().hex[:8]}@example.com"
    limit = settings.LOGIN_RATE_LIMIT_PER_MINUTE
    codes = [client.post("/auth/login", json={"email": email, "password": "wrong"}).status_code
             for _ in range(limit + 2)]
    assert codes == [401] * limit + [429, 429]
    # A different account from the same client is unaffected
    assert client.post("/auth/login", json={"email": "rahul.k@rvce.edu.in", "password": PASSWORD}).status_code == 200


def test_successful_logins_are_not_limited():
    for _ in range(settings.LOGIN_RATE_LIMIT_PER_MINUTE + 3):
        assert client.post("/auth/login", json={"email": "rahul.k@rvce.edu.in", "password": PASSWORD}).status_code == 200


# --- Configuration ---

@pytest.mark.parametrize("secret", ["", "short", "your_jwt_secret_key_here_change_to_random_string"])
def test_api_refuses_weak_or_missing_secret_key(secret):
    with pytest.raises(ValueError):
        Settings(_env_file=None, SECRET_KEY=secret)


def test_missing_secret_key_is_refused(monkeypatch):
    monkeypatch.delenv("SECRET_KEY", raising=False)
    with pytest.raises(ValueError):
        Settings(_env_file=None)


def test_env_example_parses_once_a_secret_is_supplied(monkeypatch):
    for name in ("ALLOWED_EXTENSIONS", "CORS_ORIGINS"):
        monkeypatch.delenv(name, raising=False)
    example = os.path.join(os.path.dirname(__file__), "..", ".env.example")
    parsed = Settings(_env_file=example, SECRET_KEY=VALID_SECRET)
    assert parsed.ALLOWED_EXTENSIONS == ["jpg", "jpeg", "png"]
    assert parsed.CORS_ORIGINS == ["http://localhost:3000", "http://10.0.2.2:8000"]


def test_json_lists_in_env_still_work():
    parsed = Settings(_env_file=None, SECRET_KEY=VALID_SECRET, ALLOWED_EXTENSIONS='["png"]')
    assert parsed.ALLOWED_EXTENSIONS == ["png"]


# --- NLP switch and analytics ---

def test_nlp_disabled_is_reported_and_complaints_still_work(users, root_db, monkeypatch):
    monkeypatch.setattr(settings, "NLP_ENABLED", False)
    headers = users["student"][0]
    assert client.post("/nlp/suggest", json={"text": "Fan sparks in the lab"}, headers=headers).status_code == 503
    assert client.get("/nlp/health", headers=headers).json()["enabled"] is False
    new_complaint(users, root_db)


def test_nlp_health_when_enabled(users):
    data = client.get("/nlp/health", headers=users["student"][0]).json()
    assert data["enabled"] is True
    assert data["category_model"] is True


def test_room_analytics(users, root_db):
    new_complaint(users, root_db)
    assert client.get("/analytics/rooms", headers=users["student"][0]).status_code == 403
    rows = client.get("/analytics/rooms", headers=users["authority"][0]).json()
    assert rows and {"room_name", "building_name", "total_complaints", "open_complaints"} <= rows[0].keys()
    assert [r["total_complaints"] for r in rows] == sorted((r["total_complaints"] for r in rows), reverse=True)
