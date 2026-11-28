"""
FastAPI Integration & API End-to-End Tests
Tests auth, campus, complaints lifecycle, analytics, and NLP endpoints
"""

import os
import sys
from datetime import datetime
import pytest
from fastapi.testclient import TestClient

# Ensure backend directory is in python path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend")))

from app.main import app

client = TestClient(app)


def get_token(email: str = "admin@rvce.edu.in", password: str = "password123") -> str:
    """Helper to authenticate and retrieve bearer token"""
    response = client.post("/auth/login", json={"email": email, "password": password})
    assert response.status_code == 200, f"Login failed for {email}: {response.text}"
    return response.json()["access_token"]


def test_root_and_health():
    """Test API root and health check endpoints"""
    res = client.get("/")
    assert res.status_code == 200
    assert res.json()["status"] == "running"

    res_health = client.get("/health")
    assert res_health.status_code == 200
    data = res_health.json()
    assert data["status"] == "healthy"
    assert data["mysql"] is True


def test_auth_logins_all_roles():
    """Verify demo credentials for all roles"""
    roles_credentials = [
        ("admin@rvce.edu.in", "admin"),
        ("hod.cse@rvce.edu.in", "authority"),
        ("ramesh.m@rvce.edu.in", "maintenance_staff"),
        ("priya.sharma@rvce.edu.in", "faculty"),
        ("rahul.k@rvce.edu.in", "student"),
    ]

    for email, expected_role in roles_credentials:
        res = client.post("/auth/login", json={"email": email, "password": "password123"})
        assert res.status_code == 200, f"Login failed for {email}"
        data = res.json()
        assert "access_token" in data
        assert data["user"]["role"] == expected_role


def test_auth_login_invalid_credentials():
    """Verify login failure for wrong credentials"""
    res = client.post("/auth/login", json={"email": "admin@rvce.edu.in", "password": "wrongpassword"})
    assert res.status_code == 401


def test_campus_endpoints():
    """Test campus browsing endpoints (buildings, floors, rooms, assets)"""
    token = get_token("student@rvce.edu.in" if False else "rahul.k@rvce.edu.in")
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Buildings
    res_b = client.get("/campus/buildings", headers=headers)
    assert res_b.status_code == 200
    buildings = res_b.json()
    assert len(buildings) >= 3
    b_id = buildings[0]["building_id"]

    # 2. Floors
    res_f = client.get(f"/campus/buildings/{b_id}/floors", headers=headers)
    assert res_f.status_code == 200
    floors = res_f.json()
    assert len(floors) > 0
    f_id = floors[0]["floor_id"]

    # 3. Rooms
    res_r = client.get(f"/campus/floors/{f_id}/rooms", headers=headers)
    assert res_r.status_code == 200
    rooms = res_r.json()
    assert len(rooms) > 0
    r_id = rooms[0]["room_id"]

    # 4. Assets
    res_a = client.get(f"/campus/rooms/{r_id}/assets", headers=headers)
    assert res_a.status_code == 200
    assets = res_a.json()
    assert isinstance(assets, list)


def test_campus_rooms_follow_the_college_layout_in_natural_order():
    """Rooms are listed as the app's Room dropdown shows them: numbered rooms in numeric order
    (Lab 5 to Lab 10, not Lab 10 first), then washroom and staircase."""
    headers = {"Authorization": f"Bearer {get_token('rahul.k@rvce.edu.in')}"}
    buildings = {b["name"]: b["building_id"] for b in client.get("/campus/buildings", headers=headers).json()}

    def rooms(building, floor_no):
        floors = client.get(f"/campus/buildings/{buildings[building]}/floors", headers=headers).json()
        floor_id = next(f["floor_id"] for f in floors if f["floor_no"] == floor_no)
        return [r["name"] for r in client.get(f"/campus/floors/{floor_id}/rooms", headers=headers).json()]

    assert rooms("Laboratory Building", 1) == [f"Lab {n}" for n in range(5, 11)] + ["Washroom", "Staircase"]
    assert rooms("Laboratory Building", 2)[-4:-2] == ["PG Lab 15", "PG Lab 16"]
    assert rooms("Classroom Building", 4)[:4] == ["Classroom 401", "Classroom 402", "Classroom 403", "Classroom 404"]
    assert {"Classroom 001", "Classroom 004"} <= set(rooms("Classroom Building", 0))
    assert rooms("Staff Room Building", 0)[:2] == ["HOD Office", "Office Room"]
    assert rooms("Staff Room Building", 3)[0] == "Staff Room"


def test_complaint_lifecycle_workflow():
    """
    Test full complaint lifecycle via API:
    1. Student registers complaint
    2. Faculty views complaint (verifies incharge_id query)
    3. Authority assigns complaint to staff
    4. Staff updates status to in_progress and resolved
    5. Student gives feedback accepting resolution -> closed
    """
    student_token = get_token("rahul.k@rvce.edu.in")
    authority_token = get_token("hod.cse@rvce.edu.in")
    faculty_token = get_token("priya.sharma@rvce.edu.in")
    staff_token = get_token("ramesh.m@rvce.edu.in")

    student_headers = {"Authorization": f"Bearer {student_token}"}
    authority_headers = {"Authorization": f"Bearer {authority_token}"}
    faculty_headers = {"Authorization": f"Bearer {faculty_token}"}
    staff_headers = {"Authorization": f"Bearer {staff_token}"}

    # Get a room
    rooms_res = client.get("/campus/buildings", headers=student_headers)
    b_id = rooms_res.json()[0]["building_id"]
    f_id = client.get(f"/campus/buildings/{b_id}/floors", headers=student_headers).json()[0]["floor_id"]
    r_id = client.get(f"/campus/floors/{f_id}/rooms", headers=student_headers).json()[0]["room_id"]

    # 1. Student creates complaint
    create_payload = {
        "room_id": r_id,
        "category": "electrical",
        "description": "API Test: Projector display power light flickering constantly",
        "priority": "medium"
    }
    create_res = client.post("/complaints", data=create_payload, headers=student_headers)
    assert create_res.status_code == 201, f"Create failed: {create_res.text}"
    complaint_data = create_res.json()
    cid = complaint_data["complaint_id"]
    assert complaint_data["status"] == "registered"

    # 2. Faculty views complaints
    faculty_res = client.get("/complaints", headers=faculty_headers)
    assert faculty_res.status_code == 200

    # 3. Authority assigns complaint to staff (Ramesh = user_id 3)
    # Fetch Ramesh's user_id from staff login
    staff_info_res = client.post("/auth/login", json={"email": "ramesh.m@rvce.edu.in", "password": "password123"})
    staff_id = staff_info_res.json()["user"]["user_id"]

    assign_res = client.post(
        f"/complaints/{cid}/assign",
        json={"staff_id": staff_id, "remarks": "Assigned via API test"},
        headers=authority_headers
    )
    assert assign_res.status_code == 200, f"Assign failed: {assign_res.text}"

    # 4. Staff updates status to in_progress
    status_res1 = client.patch(
        f"/complaints/{cid}/status",
        json={"status": "in_progress", "remarks": "Started repair"},
        headers=staff_headers
    )
    assert status_res1.status_code == 200, f"Status update failed: {status_res1.text}"

    # 5. Staff updates status to resolved
    status_res2 = client.patch(
        f"/complaints/{cid}/status",
        json={"status": "resolved", "remarks": "Replaced bulb"},
        headers=staff_headers
    )
    assert status_res2.status_code == 200, f"Status update failed: {status_res2.text}"

    # 6. Student gives feedback and accepts -> closed
    feedback_res = client.post(
        f"/complaints/{cid}/feedback",
        json={"rating": 5, "comment": "Excellent repair work", "accept": True},
        headers=student_headers
    )
    assert feedback_res.status_code == 200, f"Feedback failed: {feedback_res.text}"

    # 7. Check complaint detail
    detail_res = client.get(f"/complaints/{cid}", headers=student_headers)
    assert detail_res.status_code == 200
    detail_data = detail_res.json()
    assert detail_data["complaint"]["status"] == "closed"
    assert len(detail_data["status_history"]) >= 4


def test_analytics_endpoints():
    """Test analytics endpoints (authority/admin only)"""
    authority_token = get_token("hod.cse@rvce.edu.in")
    headers = {"Authorization": f"Bearer {authority_token}"}

    # Overall stats
    res_stats = client.get("/analytics/stats", headers=headers)
    assert res_stats.status_code == 200
    stats = res_stats.json()
    assert stats["total"] > 0
    assert "registered" in stats
    assert "closed" in stats

    # Building stats
    res_b = client.get("/analytics/buildings", headers=headers)
    assert res_b.status_code == 200
    assert len(res_b.json()) > 0

    # Staff workload
    res_w = client.get("/analytics/staff-workload", headers=headers)
    assert res_w.status_code == 200
    assert len(res_w.json()) > 0

    # Recurring faults
    res_f = client.get("/analytics/recurring-faults", headers=headers)
    assert res_f.status_code == 200

    # Escalations
    res_e = client.get("/analytics/escalations", headers=headers)
    assert res_e.status_code == 200

    # Run escalation check
    res_chk = client.post("/analytics/run-escalation-check", headers=headers)
    assert res_chk.status_code == 200


def test_nlp_suggest_endpoint():
    """Test POST /nlp/suggest endpoint"""
    student_token = get_token("rahul.k@rvce.edu.in")
    headers = {"Authorization": f"Bearer {student_token}"}

    payload = {
        "text": "Emergency! Electrical sparks coming out of the ceiling fan in DBMS Lab immediately!"
    }
    res = client.post("/nlp/suggest", json=payload, headers=headers)
    assert res.status_code == 200
    data = res.json()
    assert data["predicted_category"] == "electrical"
    assert data["suggested_priority"] == "high"
    assert data["confidence"] > 0


def test_rbac_forbidden_endpoints_and_student_isolation():
    """
    Test RBAC: Verify 403 Forbidden for every role against forbidden endpoints,
    and verify a student cannot read another student's complaint.
    """
    student_token = get_token("rahul.k@rvce.edu.in")
    other_student_token = get_token("sneha.a@rvce.edu.in")
    faculty_token = get_token("priya.sharma@rvce.edu.in")
    staff_token = get_token("ramesh.m@rvce.edu.in")

    student_headers = {"Authorization": f"Bearer {student_token}"}
    other_student_headers = {"Authorization": f"Bearer {other_student_token}"}
    faculty_headers = {"Authorization": f"Bearer {faculty_token}"}
    staff_headers = {"Authorization": f"Bearer {staff_token}"}

    # 1. Student forbidden endpoints
    # Analytics stats
    res = client.get("/analytics/stats", headers=student_headers)
    assert res.status_code == 403, f"Expected 403 for student on /analytics/stats, got {res.status_code}"
    # Analytics trigger escalation
    res = client.post("/analytics/run-escalation-check", headers=student_headers)
    assert res.status_code == 403
    # Assign complaint
    res = client.post("/complaints/1/assign", json={"staff_id": 3, "remarks": "hacked"}, headers=student_headers)
    assert res.status_code == 403

    # 2. Faculty forbidden endpoints
    res = client.get("/analytics/stats", headers=faculty_headers)
    assert res.status_code == 403
    res = client.post("/analytics/run-escalation-check", headers=faculty_headers)
    assert res.status_code == 403
    res = client.post("/complaints/1/assign", json={"staff_id": 3, "remarks": "hacked"}, headers=faculty_headers)
    assert res.status_code == 403

    # 3. Maintenance Staff forbidden endpoints
    res = client.get("/analytics/stats", headers=staff_headers)
    assert res.status_code == 403
    res = client.post("/analytics/run-escalation-check", headers=staff_headers)
    assert res.status_code == 403
    res = client.post("/complaints/1/assign", json={"staff_id": 3, "remarks": "hacked"}, headers=staff_headers)
    assert res.status_code == 403

    # 4. Student isolation: Student cannot read another student's complaint
    # Student 1 (Rahul) creates complaint
    rooms_res = client.get("/campus/buildings", headers=student_headers)
    b_id = rooms_res.json()[0]["building_id"]
    f_id = client.get(f"/campus/buildings/{b_id}/floors", headers=student_headers).json()[0]["floor_id"]
    r_id = client.get(f"/campus/floors/{f_id}/rooms", headers=student_headers).json()[0]["room_id"]

    create_res = client.post("/complaints", json={
        "room_id": r_id,
        "category": "electrical",
        "description": "Rahul personal private complaint for RBAC test",
        "priority": "low"
    }, headers=student_headers)
    assert create_res.status_code == 201
    cid = create_res.json()["complaint_id"]

    # Student 1 can read own complaint
    read_own = client.get(f"/complaints/{cid}", headers=student_headers)
    assert read_own.status_code == 200

    # Student 2 (Sneha) attempts to read Student 1's complaint -> 403 Forbidden
    read_other = client.get(f"/complaints/{cid}", headers=other_student_headers)
    assert read_other.status_code == 403
    assert "Access denied" in read_other.json()["detail"]


def test_sql_injection_defense():
    """Verify system is resilient against SQL-injection payloads on login and text fields"""
    # 1. SQL Injection on login email & password
    sqli_payloads = [
        "admin@rvce.edu.in' OR '1'='1",
        "' OR '1'='1' --",
        "admin' --",
        "' UNION SELECT 1, 'admin', 'admin@rvce.edu.in', 'pwd', 1, 'active' --",
        "admin@rvce.edu.in'; DROP TABLE complaint; --"
    ]

    for payload in sqli_payloads:
        res = client.post("/auth/login", json={"email": payload, "password": "password123"})
        assert res.status_code in (401, 422), f"SQL injection payload {payload} did not fail safely: {res.status_code}"

    # 2. SQL injection on complaint creation text fields
    student_token = get_token("rahul.k@rvce.edu.in")
    headers = {"Authorization": f"Bearer {student_token}"}
    rooms_res = client.get("/campus/buildings", headers=headers)
    b_id = rooms_res.json()[0]["building_id"]
    f_id = client.get(f"/campus/buildings/{b_id}/floors", headers=headers).json()[0]["floor_id"]
    r_id = client.get(f"/campus/floors/{f_id}/rooms", headers=headers).json()[0]["room_id"]

    sqli_text = "'; DROP TABLE complaint; SELECT * FROM users WHERE '1'='1"
    create_res = client.post("/complaints", json={
        "room_id": r_id,
        "category": "electrical",
        "description": sqli_text,
        "priority": "medium"
    }, headers=headers)
    assert create_res.status_code == 201, f"Parameterized insert failed: {create_res.text}"
    cid = create_res.json()["complaint_id"]

    # Verify text was stored verbatim and table was NOT dropped
    detail_res = client.get(f"/complaints/{cid}", headers=headers)
    assert detail_res.status_code == 200
    assert detail_res.json()["complaint"]["description"] == sqli_text


def test_upload_validation_wrong_type_and_oversize():
    """Test file upload validation: wrong extension, wrong magic bytes, and oversize rejection"""
    student_token = get_token("rahul.k@rvce.edu.in")
    headers = {"Authorization": f"Bearer {student_token}"}

    rooms_res = client.get("/campus/buildings", headers=headers)
    b_id = rooms_res.json()[0]["building_id"]
    f_id = client.get(f"/campus/buildings/{b_id}/floors", headers=headers).json()[0]["floor_id"]
    r_id = client.get(f"/campus/floors/{f_id}/rooms", headers=headers).json()[0]["room_id"]

    create_res = client.post("/complaints", json={
        "room_id": r_id,
        "category": "furniture",
        "description": "Upload validation complaint test",
        "priority": "low"
    }, headers=headers)
    cid = create_res.json()["complaint_id"]

    # 1. Disallowed extension (.exe, .pdf, .sh)
    exe_file = {"file": ("malware.exe", b"MZ\x90\x00\x03\x00\x00\x00", "application/x-msdownload")}
    res_exe = client.post(f"/complaints/{cid}/upload-photo", files=exe_file, headers=headers)
    assert res_exe.status_code == 400
    assert "not allowed" in res_exe.json()["detail"].lower()

    # 2. Disallowed extension (.txt)
    txt_file = {"file": ("notes.txt", b"plain text notes", "text/plain")}
    res_txt = client.post(f"/complaints/{cid}/upload-photo", files=txt_file, headers=headers)
    assert res_txt.status_code == 400

    # 3. Spoofed extension: named .jpg but content is plain ASCII
    fake_jpg = {"file": ("fake.jpg", b"This is just ASCII text not real JPEG binary data", "image/jpeg")}
    res_fake = client.post(f"/complaints/{cid}/upload-photo", files=fake_jpg, headers=headers)
    assert res_fake.status_code == 400
    assert "format" in res_fake.json()["detail"].lower()

    # 4. Oversize file (> 10MB)
    # 10.5 MB payload starting with valid JPEG header
    oversize_bytes = b"\xff\xd8\xff\xe0" + (b"0" * (11 * 1024 * 1024))
    oversize_file = {"file": ("oversize.jpg", oversize_bytes, "image/jpeg")}
    res_oversize = client.post(f"/complaints/{cid}/upload-photo", files=oversize_file, headers=headers)
    assert res_oversize.status_code == 400
    assert "exceeds maximum" in res_oversize.json()["detail"].lower()

    # 5. Valid JPEG succeeds
    valid_jpeg = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x01\x00`\x00`\x00\x00\xff\xdb\x00C\x00\xff\xd9"
    valid_file = {"file": ("valid.jpg", valid_jpeg, "image/jpeg")}
    res_valid = client.post(f"/complaints/{cid}/upload-photo", files=valid_file, headers=headers)
    assert res_valid.status_code == 200


def test_notifications_endpoints_and_patch_mark_read():
    """Test GET /notifications and PATCH /notifications/{id}/read"""
    student_token = get_token("rahul.k@rvce.edu.in")
    headers = {"Authorization": f"Bearer {student_token}"}

    # Fetch current user notifications
    res = client.get("/notifications", headers=headers)
    assert res.status_code == 200
    notifications = res.json()
    assert isinstance(notifications, list)

    if notifications:
        notif_id = notifications[0]["id"]
        # Mark read via PATCH /notifications/{id}/read
        patch_res = client.patch(f"/notifications/{notif_id}/read", headers=headers)
        assert patch_res.status_code == 200
        assert patch_res.json()["read"] is True

        # Update read via PATCH /notifications/{id}
        patch_res2 = client.patch(f"/notifications/{notif_id}", json={"read": False}, headers=headers)
        assert patch_res2.status_code == 200
        assert patch_res2.json()["read"] is False

    # Non-existent notification returns 404
    non_existent = "000000000000000000000000"
    res_404 = client.patch(f"/notifications/{non_existent}/read", headers=headers)
    assert res_404.status_code == 404


def test_mongo_failure_is_non_fatal(monkeypatch):
    """Verify that if MongoDB is down or fails, API core operations still succeed"""
    student_token = get_token("rahul.k@rvce.edu.in")
    headers = {"Authorization": f"Bearer {student_token}"}

    # Simulate MongoDB being completely down by returning None
    monkeypatch.setattr("app.db.get_mongodb_database", lambda: None)
    monkeypatch.setattr("app.routers.complaints.get_mongodb_database", lambda: None)
    monkeypatch.setattr("app.routers.notifications.get_mongodb_database", lambda: None)
    monkeypatch.setattr("app.services.mongo_logging.get_mongodb_database", lambda: None)

    # 1. Create complaint still succeeds in MySQL
    rooms_res = client.get("/campus/buildings", headers=headers)
    b_id = rooms_res.json()[0]["building_id"]
    f_id = client.get(f"/campus/buildings/{b_id}/floors", headers=headers).json()[0]["floor_id"]
    r_id = client.get(f"/campus/floors/{f_id}/rooms", headers=headers).json()[0]["room_id"]

    create_res = client.post("/complaints", json={
        "room_id": r_id,
        "category": "electrical",
        "description": "Complaint created during MongoDB outage simulation",
        "priority": "medium"
    }, headers=headers)
    assert create_res.status_code == 201
    cid = create_res.json()["complaint_id"]

    # 2. Read complaint detail succeeds (uses local fallback / empty photos without crash)
    detail_res = client.get(f"/complaints/{cid}", headers=headers)
    assert detail_res.status_code == 200
    assert detail_res.json()["complaint"]["complaint_id"] == cid

    # 3. NLP suggest succeeds without crash
    nlp_res = client.post("/nlp/suggest", json={"text": "Lights flickering in lab"}, headers=headers)
    assert nlp_res.status_code == 200

    # 4. Notifications gracefully returns empty list
    notif_res = client.get("/notifications", headers=headers)
    assert notif_res.status_code == 200
    assert notif_res.json() == []


def test_admin_management_crud_and_rbac():
    """Verify admin endpoints: users list/status, rooms list/add, assets list/add/status, and RBAC"""
    admin_token = get_token("admin@rvce.edu.in")
    student_token = get_token("rahul.k@rvce.edu.in")
    authority_token = get_token("hod.cse@rvce.edu.in")
    admin_headers = {"Authorization": f"Bearer {admin_token}"}
    student_headers = {"Authorization": f"Bearer {student_token}"}
    auth_headers = {"Authorization": f"Bearer {authority_token}"}

    # 1. Non-admin (student) cannot access /admin/users (403)
    res_403 = client.get("/admin/users", headers=student_headers)
    assert res_403.status_code == 403

    # 2. Admin can list users
    users_res = client.get("/admin/users", headers=admin_headers)
    assert users_res.status_code == 200
    users_list = users_res.json()
    assert len(users_list) > 0

    # 3. Admin can update user status (activate/deactivate)
    target_user_id = users_list[0]["user_id"]
    stat_res = client.patch(f"/admin/users/{target_user_id}/status", json={"status": "active"}, headers=admin_headers)
    assert stat_res.status_code == 200

    # 4. List admin rooms
    rooms_res = client.get("/admin/rooms", headers=admin_headers)
    assert rooms_res.status_code == 200
    assert len(rooms_res.json()) > 0
    first_floor_id = rooms_res.json()[0]["floor_id"]

    # 5. Admin can create a new room
    new_room_no = f"R{int(datetime.now().timestamp()) % 10000}"
    create_room_res = client.post("/admin/rooms", json={
        "floor_id": first_floor_id,
        "room_no": new_room_no,
        "name": f"Test Room {new_room_no}",
        "type": "classroom",
        "capacity": 50
    }, headers=admin_headers)
    assert create_room_res.status_code == 201

    # Student cannot create room (403)
    room_403 = client.post("/admin/rooms", json={
        "floor_id": first_floor_id,
        "room_no": "R403",
        "name": "Forbidden Room",
        "type": "classroom",
        "capacity": 50
    }, headers=student_headers)
    assert room_403.status_code == 403

    # 6. Admin can list assets
    assets_res = client.get("/admin/assets", headers=admin_headers)
    assert assets_res.status_code == 200
    assets_list = assets_res.json()
    assert len(assets_list) > 0

    # 7. Admin can create an asset
    target_room_id = assets_list[0]["room_id"]
    create_asset_res = client.post("/admin/assets", json={
        "room_id": target_room_id,
        "name": "New Projector Test",
        "category": "equipment",
        "working_status": "working"
    }, headers=admin_headers)
    assert create_asset_res.status_code == 201

    # 8. Authority / Admin can update asset status
    target_asset_id = assets_list[0]["asset_id"]
    update_asset_res = client.patch(f"/admin/assets/{target_asset_id}/status", json={
        "working_status": "under_repair"
    }, headers=auth_headers)
    assert update_asset_res.status_code == 200


def test_complaints_priority_update_and_filters():
    """Verify authority change priority and my_rooms/escalated filters"""
    auth_token = get_token("hod.cse@rvce.edu.in")
    student_token = get_token("rahul.k@rvce.edu.in")
    faculty_token = get_token("priya.sharma@rvce.edu.in")
    auth_headers = {"Authorization": f"Bearer {auth_token}"}
    student_headers = {"Authorization": f"Bearer {student_token}"}
    faculty_headers = {"Authorization": f"Bearer {faculty_token}"}

    # 1. Fetch complaints
    comp_res = client.get("/complaints", headers=auth_headers)
    assert comp_res.status_code == 200
    assert len(comp_res.json()) > 0
    cid = comp_res.json()[0]["complaint_id"]

    # 2. Student cannot change priority (403)
    prio_403 = client.patch(f"/complaints/{cid}/priority", json={"priority": "high"}, headers=student_headers)
    assert prio_403.status_code == 403

    # 3. Authority can change priority
    prio_res = client.patch(f"/complaints/{cid}/priority", json={"priority": "high"}, headers=auth_headers)
    assert prio_res.status_code == 200

    # 4. Filter escalated complaints
    esc_res = client.get("/complaints?escalated=true", headers=auth_headers)
    assert esc_res.status_code == 200

    # 5. Faculty my_rooms filter
    my_rooms_res = client.get("/complaints?my_rooms=true", headers=faculty_headers)
    assert my_rooms_res.status_code == 200



