"""
Live End-to-End Test Suite against real running API
Tests RBAC across all 5 roles (student, faculty, staff, authority, admin),
forbidden action 403 enforcements, complete complaint lifecycle:
  registered -> assigned -> in_progress -> resolved -> reopened -> assigned -> in_progress -> resolved -> closed,
escalation check, and notification delivery.
"""

import sys
import os
import time
import httpx
import mysql.connector
from dotenv import load_dotenv

load_dotenv(".env")
load_dotenv("backend/.env")

BASE_URL = os.getenv("API_BASE_URL", "http://localhost:8000")
PASSWORD = "password123"

ROLES_CREDS = {
    "admin": ("admin@rvce.edu.in", PASSWORD),
    "authority": ("hod.cse@rvce.edu.in", PASSWORD),
    "staff": ("ramesh.m@rvce.edu.in", PASSWORD),
    "staff2": ("suresh.m@rvce.edu.in", PASSWORD),
    "faculty": ("priya.sharma@rvce.edu.in", PASSWORD),
    "student": ("rahul.k@rvce.edu.in", PASSWORD),
    "student2": ("sneha.a@rvce.edu.in", PASSWORD),
}


# Filled in at startup so the suite keeps working after a reseed changes IDs
USER_IDS = {}
ROOM_IDS = {}


def load_room_ids(client: httpx.Client, tokens: dict):
    res = client.get("/admin/rooms", headers={"Authorization": f"Bearer {tokens['admin']}"})
    assert res.status_code == 200, res.text
    rooms = {room["name"]: room["room_id"] for room in res.json()}
    ROOM_IDS["classroom"] = rooms["Classroom 101"]
    ROOM_IDS["lab"] = rooms["DBMS Lab"]


def get_tokens(client: httpx.Client):
    tokens = {}
    print(f"[*] Authenticating all roles at {BASE_URL}...")
    for role, (email, pwd) in ROLES_CREDS.items():
        res = client.post("/auth/login", json={"email": email, "password": pwd})
        assert res.status_code == 200, f"Login failed for {role} ({email}): {res.text}"
        tokens[role] = res.json()["access_token"]
        USER_IDS[role] = res.json()["user"]["user_id"]
        print(f"    [OK] Logged in as {role.upper():<10} ({email})")
    return tokens


def test_rbac_and_forbidden_actions(client: httpx.Client, tokens: dict):
    print("\n" + "=" * 70)
    print(" 1. ROLE-BASED ACCESS CONTROL & 403 FORBIDDEN ENFORCEMENT")
    print("=" * 70)

    # Student forbidden actions
    s_headers = {"Authorization": f"Bearer {tokens['student']}"}
    res1 = client.post("/admin/rooms", json={"floor_id": 1, "room_no": "R999", "name": "Hack Room", "type": "lab"}, headers=s_headers)
    assert res1.status_code == 403, f"Expected 403 for student create room, got {res1.status_code}"
    print("    [OK] Student forbidden from POST /admin/rooms -> 403")

    res2 = client.get("/analytics/stats", headers=s_headers)
    assert res2.status_code == 403, f"Expected 403 for student analytics, got {res2.status_code}"
    print("    [OK] Student forbidden from GET /analytics/stats -> 403")

    res3 = client.post("/complaints/1/assign", json={"staff_id": USER_IDS["staff"], "remarks": "hack"}, headers=s_headers)
    assert res3.status_code == 403, f"Expected 403 for student assign complaint, got {res3.status_code}"
    print("    [OK] Student forbidden from POST /complaints/{id}/assign -> 403")

    # Faculty forbidden actions
    f_headers = {"Authorization": f"Bearer {tokens['faculty']}"}
    res4 = client.post("/admin/rooms", json={"floor_id": 1, "room_no": "R999", "name": "Hack Room", "type": "lab"}, headers=f_headers)
    assert res4.status_code == 403, f"Expected 403 for faculty create room, got {res4.status_code}"
    print("    [OK] Faculty forbidden from POST /admin/rooms -> 403")

    res5 = client.get("/analytics/stats", headers=f_headers)
    assert res5.status_code == 403, f"Expected 403 for faculty analytics, got {res5.status_code}"
    print("    [OK] Faculty forbidden from GET /analytics/stats -> 403")

    # Staff forbidden actions
    st_headers = {"Authorization": f"Bearer {tokens['staff']}"}
    res6 = client.get("/analytics/stats", headers=st_headers)
    assert res6.status_code == 403, f"Expected 403 for staff analytics, got {res6.status_code}"
    print("    [OK] Staff forbidden from GET /analytics/stats -> 403")

    res7 = client.post("/complaints/1/assign", json={"staff_id": USER_IDS["staff2"], "remarks": "staff assign"}, headers=st_headers)
    assert res7.status_code == 403, f"Expected 403 for staff assign complaint, got {res7.status_code}"
    print("    [OK] Staff forbidden from POST /complaints/{id}/assign -> 403")

    res7b = client.post("/admin/rooms", json={"floor_id": 1, "room_no": "R999", "name": "Staff Room", "type": "lab"}, headers=st_headers)
    assert res7b.status_code == 403, f"Expected 403 for staff create room, got {res7b.status_code}"
    print("    [OK] Staff forbidden from POST /admin/rooms -> 403")

    # Authority forbidden actions (Authority cannot manage admin users or create rooms)
    auth_headers = {"Authorization": f"Bearer {tokens['authority']}"}
    res8 = client.post("/admin/rooms", json={"floor_id": 1, "room_no": "R999", "name": "Authority Room", "type": "lab"}, headers=auth_headers)
    assert res8.status_code == 403, f"Expected 403 for authority create room, got {res8.status_code}"
    print("    [OK] Authority forbidden from POST /admin/rooms -> 403")

    res9 = client.patch("/admin/users/1/status", json={"status": "inactive"}, headers=auth_headers)
    assert res9.status_code == 403, f"Expected 403 for authority update user status, got {res9.status_code}"
    print("    [OK] Authority forbidden from PATCH /admin/users/{id}/status -> 403")

    # Student Horizontal Isolation: Student 2 cannot access Student 1's private complaint
    s2_headers = {"Authorization": f"Bearer {tokens['student2']}"}
    res10 = client.post("/complaints", json={
        "room_id": ROOM_IDS["classroom"],
        "category": "electrical",
        "description": "Rahul isolated test complaint for horizontal check",
        "priority": "low"
    }, headers=s_headers)
    assert res10.status_code == 201
    temp_cid = res10.json()["complaint_id"]

    res11 = client.get(f"/complaints/{temp_cid}", headers=s2_headers)
    assert res11.status_code == 403, f"Expected 403 for student horizontal access, got {res11.status_code}"
    print("    [OK] Student horizontal isolation verified: student2 cannot view student1 complaint -> 403")

    # Student cannot change status of a complaint (their own or anyone else's)
    res12 = client.patch(f"/complaints/{temp_cid}/status", json={"status": "in_progress"}, headers=s2_headers)
    assert res12.status_code == 403, f"Expected 403 for student status change, got {res12.status_code}"
    print("    [OK] Student forbidden from PATCH /complaints/{id}/status -> 403")

    # Student cannot add photos to another student's complaint
    photo = {"file": ("a.jpg", b"\xFF\xD8\xFF\xE0\x00\x10JFIF" + b"\x00" * 50, "image/jpeg")}
    res13 = client.post(f"/complaints/{temp_cid}/photos", files=photo, headers=s2_headers)
    assert res13.status_code == 403, f"Expected 403 for foreign photo upload, got {res13.status_code}"
    print("    [OK] Student forbidden from uploading to another student's complaint -> 403")

    # Self-registration cannot create privileged accounts
    res14 = client.post("/auth/register", json={
        "name": "Attacker", "email": f"attacker{int(time.time())}@example.com",
        "identifier": f"ATT{int(time.time())}", "password": "attackerpass", "role": "admin",
    })
    assert res14.status_code == 403, f"Expected 403 for admin self-registration, got {res14.status_code}"
    print("    [OK] Self-registration as admin refused -> 403")

    # Repeated denied requests must not exhaust the connection pool (size 10)
    for _ in range(25):
        assert client.get(f"/complaints/{temp_cid}", headers=s2_headers).status_code == 403
    assert client.get("/health").json()["mysql"] is True
    print("    [OK] 25 denied requests in a row: API and connection pool still healthy")

    print("[+] All RBAC 403 forbidden constraints verified successfully.")


def test_full_lifecycle(client: httpx.Client, tokens: dict):
    print("\n" + "=" * 70)
    print(" 2. FULL COMPLAINT LIFECYCLE & REOPEN WORKFLOW")
    print("=" * 70)

    student_headers = {"Authorization": f"Bearer {tokens['student']}"}
    admin_headers = {"Authorization": f"Bearer {tokens['admin']}"}
    authority_headers = {"Authorization": f"Bearer {tokens['authority']}"}
    staff1_headers = {"Authorization": f"Bearer {tokens['staff']}"}
    staff2_headers = {"Authorization": f"Bearer {tokens['staff2']}"}

    # Step 1: Student creates complaint (registered)
    print("\n[*] Step 1: Student creates new complaint...")
    create_payload = {
        "room_id": ROOM_IDS["classroom"],
        "category": "electrical",
        "description": "Ceiling fan speed regulator sparking violently during morning class",
        "priority": "high"
    }
    res = client.post("/complaints", json=create_payload, headers=student_headers)
    assert res.status_code == 201, f"Failed creating complaint: {res.text}"
    cid = res.json()["complaint_id"]
    status = res.json()["status"]
    print(f"    [OK] Complaint #{cid} created with status '{status}'")
    assert status == "registered"

    # Step 2: Authority assigns to Staff 1 (registered -> assigned)
    print("\n[*] Step 2: Authority assigns complaint to Staff 1 (Ramesh)...")
    res = client.post(f"/complaints/{cid}/assign", json={"staff_id": USER_IDS["staff"], "remarks": "Please attend immediately"}, headers=authority_headers)
    assert res.status_code == 200, f"Assignment failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "assigned"
    print(f"    [OK] Complaint #{cid} assigned to staff_id={USER_IDS['staff']}, status='{detail['complaint']['status']}'")

    # Step 3: Staff 1 starts work (assigned -> in_progress)
    print("\n[*] Step 3: Staff 1 moves complaint to in_progress...")
    res = client.patch(f"/complaints/{cid}/status", json={"status": "in_progress", "remarks": "Arrived at Classroom 101 with tools"}, headers=staff1_headers)
    assert res.status_code == 200, f"Status update failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "in_progress"
    print(f"    [OK] Complaint #{cid} updated to status='{detail['complaint']['status']}'")

    # Step 4: Staff 1 uploads completion photo and resolves (in_progress -> resolved)
    print("\n[*] Step 4: Staff 1 uploads completion photo and marks resolved...")
    dummy_photo = ("completion.jpg", b"\xFF\xD8\xFF\xE0\x00\x10JFIF" + b"\x00" * 100, "image/jpeg")
    photo_res = client.post(f"/complaints/{cid}/completion-photo", files={"photo": dummy_photo}, headers=staff1_headers)
    assert photo_res.status_code == 200, f"Photo upload failed: {photo_res.text}"
    print(f"    [OK] Completion photo uploaded successfully")

    # The photo is protected: no token -> refused, reporter -> served
    photo_detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    photo_url = "/" + photo_detail["photos"][0]["file_path"]
    assert client.get(photo_url).status_code in (401, 403)
    assert client.get(photo_url, headers=student_headers).status_code == 200
    print(f"    [OK] Photo refused without a token, served to the reporter")

    res = client.patch(f"/complaints/{cid}/status", json={"status": "resolved", "remarks": "Replaced faulty switch capacitor"}, headers=staff1_headers)
    assert res.status_code == 200, f"Resolve failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "resolved"
    print(f"    [OK] Complaint #{cid} updated to status='{detail['complaint']['status']}'")

    # Step 5: Student rejects resolution (resolved -> reopened)
    print("\n[*] Step 5: Student rejects resolution via feedback (rating=2, accept=False)...")
    feedback_payload = {
        "rating": 2,
        "comment": "Fan regulator is still sparking when turned to speed 5",
        "accept": False
    }
    res = client.post(f"/complaints/{cid}/feedback", json=feedback_payload, headers=student_headers)
    assert res.status_code == 200, f"Feedback submission failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "reopened"
    print(f"    [OK] Complaint #{cid} rejected and status is now '{detail['complaint']['status']}'")

    # Step 6: Admin reassigns to Staff 2 (reopened -> assigned)
    print("\n[*] Step 6: Admin reassigns reopened complaint to Staff 2 (Suresh)...")
    res = client.post(f"/complaints/{cid}/assign", json={"staff_id": USER_IDS["staff2"], "remarks": "Second inspection required, senior electrician assigned"}, headers=admin_headers)
    assert res.status_code == 200, f"Reassignment failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "assigned"
    print(f"    [OK] Complaint #{cid} reassigned to staff_id={USER_IDS['staff2']}, status='{detail['complaint']['status']}'")

    # Step 7: Staff 2 starts work (assigned -> in_progress)
    print("\n[*] Step 7: Staff 2 moves complaint to in_progress...")
    res = client.patch(f"/complaints/{cid}/status", json={"status": "in_progress", "remarks": "Complete wiring harness overhaul"}, headers=staff2_headers)
    assert res.status_code == 200, f"Status update failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "in_progress"
    print(f"    [OK] Complaint #{cid} updated to status='{detail['complaint']['status']}'")

    # Step 8: Staff 2 marks resolved (in_progress -> resolved)
    print("\n[*] Step 8: Staff 2 marks complaint resolved...")
    res = client.patch(f"/complaints/{cid}/status", json={"status": "resolved", "remarks": "Entire regulator box and wiring replaced. Tested at all 5 speeds."}, headers=staff2_headers)
    assert res.status_code == 200, f"Resolve failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "resolved"
    print(f"    [OK] Complaint #{cid} updated to status='{detail['complaint']['status']}'")

    # Step 9: Student accepts resolution (resolved -> closed)
    print("\n[*] Step 9: Student accepts resolution with 5 stars (accept=True)...")
    feedback_payload = {
        "rating": 5,
        "comment": "Working smoothly without any sparks now. Thanks!",
        "accept": True
    }
    res = client.post(f"/complaints/{cid}/feedback", json=feedback_payload, headers=student_headers)
    assert res.status_code == 200, f"Feedback submission failed: {res.text}"
    detail = client.get(f"/complaints/{cid}", headers=student_headers).json()
    assert detail["complaint"]["status"] == "closed"
    assert detail["complaint"]["closed_at"] is not None
    print(f"    [OK] Complaint #{cid} closed successfully at {detail['complaint']['closed_at']}")

    # Step 10: Verify status history audit trail
    print("\n[*] Step 10: Verifying status history audit trail...")
    assert len(detail["status_history"]) >= 7, f"Expected at least 7 history events, got {len(detail['status_history'])}"
    history = detail["status_history"]
    assert history[1]["changed_by"] == USER_IDS["authority"], "Assignment must be attributed to the authority"
    assert history[2]["changed_by"] == USER_IDS["staff"], "Work start must be attributed to the staff member"
    print(f"    [OK] Status history recorded {len(detail['status_history'])} transitions in MySQL, with the real actor:")
    for h in detail["status_history"]:
        print(f"        {h.get('old_status') or 'None':<12} -> {h['new_status']:<12} (by user {h['changed_by']}): {h.get('remarks')}")

    return cid


def test_escalation_and_notifications(client: httpx.Client, tokens: dict):
    print("\n" + "=" * 70)
    print(" 3. AUTOMATIC ESCALATION & NOTIFICATIONS")
    print("=" * 70)

    student_headers = {"Authorization": f"Bearer {tokens['student']}"}
    authority_headers = {"Authorization": f"Bearer {tokens['authority']}"}

    # 1. Create complaint to escalate
    print("\n[*] Creating high-priority complaint for escalation test...")
    res = client.post("/complaints", json={
        "room_id": ROOM_IDS["lab"],
        "category": "electrical",
        "description": "High priority power outage in DBMS lab for live escalation check",
        "priority": "high"
    }, headers=student_headers)
    assert res.status_code == 201
    cid = res.json()["complaint_id"]
    print(f"    [OK] Created complaint #{cid} (initial escalation_level=0)")

    # 2. Backdate in MySQL by 72 hours (High SLA is 48 hours)
    db_conn = mysql.connector.connect(
        host=os.getenv("MYSQL_HOST", "localhost"),
        port=int(os.getenv("MYSQL_PORT", 3306)),
        user="root",
        password=os.getenv("MYSQL_ROOT_PASSWORD", ""),
        database=os.getenv("MYSQL_DATABASE", "campus_complaint_db")
    )
    cursor = db_conn.cursor()
    cursor.execute("UPDATE complaint SET created_at = NOW() - INTERVAL 72 HOUR WHERE complaint_id = %s", (cid,))
    db_conn.commit()
    print(f"    [OK] Backdated complaint #{cid} created_at by 72 hours")

    # 3. Trigger escalation check via API endpoint
    print("\n[*] Triggering run-escalation-check via POST /analytics/run-escalation-check...")
    res = client.post("/analytics/run-escalation-check", headers=authority_headers)
    assert res.status_code == 200, f"Escalation endpoint failed: {res.text}"
    print(f"    [OK] Stored procedure run_escalation_check() completed via API")

    # 4. Verify complaint was escalated to level 1
    cursor.execute("SELECT escalation_level FROM complaint WHERE complaint_id = %s", (cid,))
    lvl = cursor.fetchone()[0]
    cursor.execute("SELECT * FROM escalation_log WHERE complaint_id = %s AND level = 1", (cid,))
    esc_log = cursor.fetchall()
    cursor.close()
    db_conn.close()

    assert lvl == 1, f"Expected escalation_level=1, got {lvl}"
    assert len(esc_log) >= 1, "Expected escalation_log record"
    print(f"    [OK] Verified in MySQL: complaint #{cid} escalated to level {lvl}")

    # 5. Verify escalation appears in authority analytics
    res = client.get("/analytics/escalations", headers=authority_headers)
    assert res.status_code == 200
    escalations = res.json()
    found = any(e["complaint_id"] == cid for e in escalations)
    assert found, f"Escalated complaint #{cid} not found in /analytics/escalations"
    print(f"    [OK] Authority verified complaint #{cid} appears in /analytics/escalations")

    # 6. Verify Notifications
    print("\n[*] Verifying notification delivery in GET /notifications...")
    staff_headers = {"Authorization": f"Bearer {tokens['staff']}"}
    notif_res = client.get("/notifications", headers=staff_headers)
    assert notif_res.status_code == 200
    notifs = notif_res.json()
    assert isinstance(notifs, list)
    print(f"    [OK] Staff fetched {len(notifs)} notification(s) from MongoDB")

    if notifs:
        sample_notif = notifs[0]
        nid = sample_notif["id"]
        print(f"    [OK] Sample notification: title='{sample_notif.get('title')}', id='{nid}', read={sample_notif.get('read')}")

        # Mark read via PATCH /notifications/{id}/read
        mark_res = client.patch(f"/notifications/{nid}/read", headers=staff_headers)
        assert mark_res.status_code == 200
        assert mark_res.json()["read"] is True
        print(f"    [OK] PATCH /notifications/{nid}/read successfully set read=True")


def main():
    print("=" * 70)
    print(" SMART CAMPUS SYSTEM: LIVE END-TO-END VERIFICATION")
    print(f" Target API: {BASE_URL}")
    print("=" * 70)

    with httpx.Client(base_url=BASE_URL, timeout=15.0) as client:
        # Check health
        health = client.get("/health").json()
        print(f"Health check: {health}")
        assert health["status"] == "healthy", "Backend must be healthy"
        assert health["mysql"] is True, "MySQL must be up"
        assert health["mongodb"] is True, "MongoDB must be up"

        tokens = get_tokens(client)
        load_room_ids(client, tokens)
        test_rbac_and_forbidden_actions(client, tokens)
        test_full_lifecycle(client, tokens)
        test_escalation_and_notifications(client, tokens)

    print("\n" + "=" * 70)
    print(" [+] ALL LIVE END-TO-END VERIFICATION CHECKS PASSED SUCCESSFULLY")
    print("=" * 70)


if __name__ == "__main__":
    main()
