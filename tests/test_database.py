"""
Database Unit & Integration Tests
Validates schema, triggers, stored procedures, views, and transactions
"""

import os
import pytest
import mysql.connector
from dotenv import load_dotenv

load_dotenv()

DB_CONFIG = {
    'host': os.environ.get('MYSQL_HOST', 'localhost'),
    'user': os.environ.get('MYSQL_ROOT_USER', 'root'),
    'password': os.environ.get('MYSQL_ROOT_PASSWORD', ''),
    'database': os.environ.get('MYSQL_DATABASE', 'campus_complaint_db'),
    'autocommit': False
}


@pytest.fixture(scope="module")
def db_conn():
    """Module-level database connection"""
    conn = mysql.connector.connect(**DB_CONFIG)
    yield conn
    conn.close()


def test_schema_tables_exist(db_conn):
    """Verify all 3NF schema tables exist"""
    cursor = db_conn.cursor()
    cursor.execute("SHOW TABLES")
    tables = {row[0] for row in cursor.fetchall()}
    cursor.close()

    expected_tables = {
        'building', 'floor', 'room', 'role', 'users', 'faculty',
        'asset', 'complaint_category', 'complaint', 'assignment',
        'status_history', 'feedback', 'escalation_policy', 'escalation_log',
        'audit_log', 'device_token'
    }
    assert expected_tables.issubset(tables), f"Missing tables: {expected_tables - tables}"


def test_trigger_invalid_status_transition(db_conn):
    """Trigger 2: Test that invalid status transition is blocked by trigger"""
    cursor = db_conn.cursor(dictionary=True)
    # Find a registered complaint
    cursor.execute("SELECT complaint_id FROM complaint WHERE status = 'registered' LIMIT 1")
    row = cursor.fetchone()
    assert row is not None, "Need at least one registered complaint for test"
    cid = row['complaint_id']

    # Attempt illegal transition directly from registered -> resolved
    with pytest.raises(mysql.connector.Error) as exc_info:
        cursor.execute("UPDATE complaint SET status = 'resolved' WHERE complaint_id = %s", (cid,))
        db_conn.commit()

    db_conn.rollback()
    assert "Invalid transition" in str(exc_info.value)
    cursor.close()


def test_trigger_asset_room_validation(db_conn):
    """Trigger 4: Test that complaint with asset in wrong room is rejected"""
    cursor = db_conn.cursor(dictionary=True)
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student_id = cursor.fetchone()['user_id']

    cursor.execute("SELECT asset_id, room_id FROM asset LIMIT 1")
    asset = cursor.fetchone()

    # Find a different room
    cursor.execute("SELECT room_id FROM room WHERE room_id != %s LIMIT 1", (asset['room_id'],))
    diff_room = cursor.fetchone()

    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']

    with pytest.raises(mysql.connector.Error) as exc_info:
        cursor.execute(
            """INSERT INTO complaint (reporter_id, room_id, asset_id, category_id, description, priority)
               VALUES (%s, %s, %s, %s, 'Asset mismatch test', 'low')""",
            (student_id, diff_room['room_id'], asset['asset_id'], category_id)
        )
        db_conn.commit()

    db_conn.rollback()
    assert "Asset does not belong to the specified room" in str(exc_info.value)
    cursor.close()


def test_procedure_assign_complaint_invalid_role(db_conn):
    """Procedure 1: Test assign_complaint rolls back when assigned to non-staff"""
    cursor = db_conn.cursor(dictionary=True)
    cursor.execute("SELECT complaint_id FROM complaint WHERE status = 'registered' LIMIT 1")
    complaint = cursor.fetchone()

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student = cursor.fetchone()

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin') LIMIT 1")
    admin = cursor.fetchone()

    with pytest.raises(mysql.connector.Error) as exc_info:
        cursor.callproc('assign_complaint', [
            complaint['complaint_id'],
            student['user_id'],
            admin['user_id'],
            'Invalid assignment to student'
        ])

    db_conn.rollback()
    assert "User is not maintenance staff" in str(exc_info.value)
    cursor.close()


def test_procedure_assign_and_lifecycle(db_conn):
    """Test full complaint lifecycle procedures: assign, update status, and close"""
    cursor = db_conn.cursor(dictionary=True)

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student_id = cursor.fetchone()['user_id']

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'maintenance_staff') LIMIT 1")
    staff_id = cursor.fetchone()['user_id']

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin') LIMIT 1")
    admin_id = cursor.fetchone()['user_id']

    cursor.execute("SELECT room_id FROM room LIMIT 1")
    room_id = cursor.fetchone()['room_id']

    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']

    # 1. Insert new registered complaint
    cursor.execute(
        """INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
           VALUES (%s, %s, %s, 'Lifecycle test complaint', 'medium')""",
        (student_id, room_id, category_id)
    )
    cid = cursor.lastrowid
    db_conn.commit()

    # 2. Assign complaint
    cursor.callproc('assign_complaint', [cid, staff_id, admin_id, 'Assigned for lifecycle test'])
    db_conn.commit()

    cursor.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['status'] == 'assigned'

    # 3. Update status to in_progress
    cursor.callproc('update_complaint_status', [cid, 'in_progress', staff_id, 'Work begun'])
    db_conn.commit()

    cursor.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['status'] == 'in_progress'

    # 4. Update status to resolved
    cursor.callproc('update_complaint_status', [cid, 'resolved', staff_id, 'Work completed'])
    db_conn.commit()

    cursor.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['status'] == 'resolved'

    # 5. Close complaint via feedback
    cursor.callproc('close_complaint', [cid, student_id, 5, 'Great work', True])
    db_conn.commit()

    cursor.execute("SELECT status, closed_at FROM complaint WHERE complaint_id = %s", (cid,))
    row = cursor.fetchone()
    assert row['status'] == 'closed'
    assert row['closed_at'] is not None

    cursor.close()


def test_views_return_data(db_conn):
    """Verify all analytics views return structured data"""
    cursor = db_conn.cursor(dictionary=True)

    views = [
        'open_complaints_by_building',
        'staff_workload',
        'avg_resolution_time_by_building',
        'avg_resolution_time_by_category',
        'complaint_detail_v'
    ]

    for view in views:
        cursor.execute(f"SELECT * FROM {view} LIMIT 5")
        rows = cursor.fetchall()
        assert rows is not None, f"View {view} query returned None"

    cursor.close()


def test_assign_complaint_rollback_leaves_state_unchanged(db_conn):
    """Verify that failure in assign_complaint rolls back all changes"""
    cursor = db_conn.cursor(dictionary=True)

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin') LIMIT 1")
    admin_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT room_id FROM room LIMIT 1")
    room_id = cursor.fetchone()['room_id']
    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']

    # 1. Create a clean registered complaint
    cursor.execute(
        """INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
           VALUES (%s, %s, %s, 'Rollback verification test complaint', 'medium')""",
        (student_id, room_id, category_id)
    )
    cid = cursor.lastrowid
    db_conn.commit()

    # Capture initial state
    cursor.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    initial_status = cursor.fetchone()['status']
    assert initial_status == 'registered'

    cursor.execute("SELECT COUNT(*) as cnt FROM assignment WHERE complaint_id = %s", (cid,))
    initial_assign_cnt = cursor.fetchone()['cnt']
    assert initial_assign_cnt == 0

    cursor.execute("SELECT COUNT(*) as cnt FROM status_history WHERE complaint_id = %s", (cid,))
    initial_history_cnt = cursor.fetchone()['cnt']

    # 2. Call assign_complaint with invalid staff (student_id is not maintenance_staff)
    with pytest.raises(mysql.connector.Error) as exc_info:
        cursor.callproc('assign_complaint', [cid, student_id, admin_id, 'Illegal assignment'])
        db_conn.commit()

    db_conn.rollback()
    assert "User is not maintenance staff" in str(exc_info.value)

    # 3. Assert all tables remain completely unchanged
    cursor.execute("SELECT status FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['status'] == 'registered'

    cursor.execute("SELECT COUNT(*) as cnt FROM assignment WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['cnt'] == initial_assign_cnt

    cursor.execute("SELECT COUNT(*) as cnt FROM status_history WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['cnt'] == initial_history_cnt

    cursor.close()


def test_closed_at_set_on_close_and_status_history_written_by_trigger(db_conn):
    """Test that trigger automatically sets closed_at and writes status_history when complaint closes"""
    cursor = db_conn.cursor(dictionary=True)

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'maintenance_staff') LIMIT 1")
    staff_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin') LIMIT 1")
    admin_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT room_id FROM room LIMIT 1")
    room_id = cursor.fetchone()['room_id']
    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']

    # 1. Create and progress complaint to resolved
    cursor.execute(
        """INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
           VALUES (%s, %s, %s, 'Trigger closed_at test complaint', 'medium')""",
        (student_id, room_id, category_id)
    )
    cid = cursor.lastrowid
    db_conn.commit()

    cursor.callproc('assign_complaint', [cid, staff_id, admin_id, 'Assigned'])
    cursor.callproc('update_complaint_status', [cid, 'in_progress', staff_id, 'Working'])
    cursor.callproc('update_complaint_status', [cid, 'resolved', staff_id, 'Resolved'])
    db_conn.commit()

    cursor.execute("SELECT closed_at FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['closed_at'] is None, "closed_at must be null before closing"

    # 2. Close the complaint via feedback
    cursor.callproc('close_complaint', [cid, student_id, 5, 'Satisfactory work', True])
    db_conn.commit()

    # 3. Verify closed_at set by trg_complaint_before_update trigger
    cursor.execute("SELECT status, closed_at FROM complaint WHERE complaint_id = %s", (cid,))
    comp_row = cursor.fetchone()
    assert comp_row['status'] == 'closed'
    assert comp_row['closed_at'] is not None

    # 4. Verify status_history entry written by trg_complaint_after_update trigger
    cursor.execute(
        """SELECT old_status, new_status FROM status_history
           WHERE complaint_id = %s
           ORDER BY history_id DESC LIMIT 1""",
        (cid,)
    )
    hist_row = cursor.fetchone()
    assert hist_row['old_status'] == 'resolved'
    assert hist_row['new_status'] == 'closed'

    cursor.close()


def test_escalation_via_run_escalation_check(db_conn):
    """Test escalation: escalation_level incremented, logged, and no duplicate escalation at same level"""
    cursor = db_conn.cursor(dictionary=True)

    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT room_id FROM room LIMIT 1")
    room_id = cursor.fetchone()['room_id']
    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']

    # 1. Create high priority complaint
    cursor.execute(
        """INSERT INTO complaint (reporter_id, room_id, category_id, description, priority, escalation_level)
           VALUES (%s, %s, %s, 'Escalation unit test overdue complaint', 'high', 0)""",
        (student_id, room_id, category_id)
    )
    cid = cursor.lastrowid

    # 2. Backdate created_at by 72 hours to exceed escalation_policy max_hours (high SLA = 48h)
    cursor.execute("UPDATE complaint SET created_at = NOW() - INTERVAL 72 HOUR WHERE complaint_id = %s", (cid,))
    db_conn.commit()

    # 3. Run escalation check procedure
    cursor.callproc('run_escalation_check')
    db_conn.commit()

    # 4. Verify escalation_level is incremented to 1
    cursor.execute("SELECT escalation_level FROM complaint WHERE complaint_id = %s", (cid,))
    c_row = cursor.fetchone()
    assert c_row['escalation_level'] == 1, f"Expected escalation_level 1, got {c_row['escalation_level']}"

    # 5. Verify escalation_log entry exists
    cursor.execute("SELECT * FROM escalation_log WHERE complaint_id = %s AND level = 1", (cid,))
    esc_rows = cursor.fetchall()
    assert len(esc_rows) == 1
    assert esc_rows[0]['escalated_to'] is not None

    # 6. Run escalation check second time immediately
    cursor.callproc('run_escalation_check')
    db_conn.commit()

    # 7. Verify no double escalation at the same level
    cursor.execute("SELECT escalation_level FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['escalation_level'] == 1, "Level must not increase again without crossing next threshold"

    cursor.execute("SELECT COUNT(*) as cnt FROM escalation_log WHERE complaint_id = %s AND level = 1", (cid,))
    assert cursor.fetchone()['cnt'] == 1, "No duplicate escalation log at level 1"

    cursor.close()


def test_app_user_cannot_update_or_delete_status_history():
    """Security verification: app_user must NOT have UPDATE or DELETE privileges on status_history"""
    app_conn = mysql.connector.connect(
        host=os.environ.get('MYSQL_HOST', 'localhost'),
        user=os.environ.get('MYSQL_USER', 'app_user'),
        password=os.environ.get('MYSQL_PASSWORD', 'app_password_change_me'),
        database=os.environ.get('MYSQL_DATABASE', 'campus_complaint_db'),
        autocommit=False
    )
    cursor = app_conn.cursor(dictionary=True)

    # 1. SELECT must succeed
    cursor.execute("SELECT history_id FROM status_history LIMIT 1")
    row = cursor.fetchone()
    assert row is not None, "Need at least one status_history record"
    hid = row['history_id']

    # 2. UPDATE must be denied by MySQL permissions
    with pytest.raises(mysql.connector.Error) as exc_update:
        cursor.execute("UPDATE status_history SET remarks = 'tampered' WHERE history_id = %s", (hid,))
        app_conn.commit()
    assert "command denied" in str(exc_update.value).lower(), f"Expected command denied, got: {exc_update.value}"
    app_conn.rollback()

    # 3. DELETE must be denied by MySQL permissions
    with pytest.raises(mysql.connector.Error) as exc_delete:
        cursor.execute("DELETE FROM status_history WHERE history_id = %s", (hid,))
        app_conn.commit()
    assert "command denied" in str(exc_delete.value).lower(), f"Expected command denied, got: {exc_delete.value}"
    app_conn.rollback()

    cursor.close()
    app_conn.close()


def _app_user_connection():
    return mysql.connector.connect(
        host=os.environ.get('MYSQL_HOST', 'localhost'),
        user=os.environ.get('MYSQL_USER', 'app_user'),
        password=os.environ.get('MYSQL_PASSWORD', 'app_password_change_me'),
        database=os.environ.get('MYSQL_DATABASE', 'campus_complaint_db'),
    )


@pytest.mark.parametrize("statement", [
    "UPDATE complaint SET status = 'closed' WHERE complaint_id = -1",
    "UPDATE complaint SET priority = 'low' WHERE complaint_id = -1",
    "UPDATE assignment SET is_active = FALSE WHERE assignment_id = -1",
    "UPDATE feedback SET rating = 5 WHERE feedback_id = -1",
    "UPDATE users SET role_id = 5 WHERE user_id = -1",
    "UPDATE users SET password_hash = 'x' WHERE user_id = -1",
    "UPDATE escalation_log SET level = 1 WHERE escalation_id = -1",
    "INSERT INTO status_history (complaint_id, new_status, changed_by) VALUES (1, 'closed', 1)",
    "INSERT INTO assignment (complaint_id, staff_id, assigned_by) VALUES (1, 1, 1)",
    "INSERT INTO feedback (complaint_id, rating) VALUES (1, 5)",
    "INSERT INTO escalation_log (complaint_id, level, escalated_to) VALUES (1, 1, 1)",
    "DELETE FROM complaint WHERE complaint_id = -1",
    "DELETE FROM users WHERE user_id = -1",
    "DROP TABLE feedback",
    "SELECT user FROM mysql.user",
])
def test_app_user_cannot_bypass_procedures(statement):
    """app_user must be denied direct writes that are reserved for DEFINER procedures"""
    conn = _app_user_connection()
    cursor = conn.cursor()
    with pytest.raises(mysql.connector.Error) as exc:
        cursor.execute(statement)
    assert "denied" in str(exc.value).lower(), f"Expected a privilege error, got: {exc.value}"
    conn.close()


def test_app_user_changes_complaint_only_through_definer_procedure(db_conn):
    """The procedure runs with its definer's rights, so it succeeds where the direct UPDATE fails"""
    cursor = db_conn.cursor(dictionary=True)
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin') LIMIT 1")
    admin_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT room_id FROM room LIMIT 1")
    room_id = cursor.fetchone()['room_id']
    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']
    cursor.execute(
        """INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
           VALUES (%s, %s, %s, 'DEFINER rights test', 'low')""",
        (admin_id, room_id, category_id)
    )
    cid = cursor.lastrowid
    db_conn.commit()

    app_conn = _app_user_connection()
    app_cursor = app_conn.cursor()
    with pytest.raises(mysql.connector.Error) as exc:
        app_cursor.execute("UPDATE complaint SET priority = 'high' WHERE complaint_id = %s", (cid,))
    assert "denied" in str(exc.value).lower()

    app_cursor.callproc('update_complaint_priority', [cid, 'high', admin_id])
    app_conn.commit()
    app_conn.close()

    db_conn.commit()  # end our snapshot so we read the new value
    cursor.execute("SELECT priority FROM complaint WHERE complaint_id = %s", (cid,))
    assert cursor.fetchone()['priority'] == 'high'
    cursor.close()


def _overdue_complaint(cursor, conn):
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'student') LIMIT 1")
    student_id = cursor.fetchone()['user_id']
    cursor.execute(
        """SELECT r.room_id, f.building_id FROM room r JOIN floor f ON r.floor_id = f.floor_id
           WHERE r.type = 'classroom' LIMIT 1"""
    )
    location = cursor.fetchone()
    cursor.execute("SELECT category_id FROM complaint_category LIMIT 1")
    category_id = cursor.fetchone()['category_id']
    cursor.execute(
        """INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
           VALUES (%s, %s, %s, 'Escalation target test', 'high')""",
        (student_id, location['room_id'], category_id)
    )
    cid = cursor.lastrowid
    cursor.execute("UPDATE complaint SET created_at = NOW() - INTERVAL 72 HOUR WHERE complaint_id = %s", (cid,))
    conn.commit()
    return cid, location['building_id']


def test_escalation_goes_to_the_buildings_authority(db_conn):
    """Each building can name its own authority; escalations go to that person"""
    cursor = db_conn.cursor(dictionary=True)
    cid, building_id = _overdue_complaint(cursor, db_conn)

    cursor.execute("SELECT authority_id FROM building WHERE building_id = %s", (building_id,))
    original = cursor.fetchone()['authority_id']
    cursor.execute("SELECT role_id FROM role WHERE role_name = 'authority'")
    authority_role = cursor.fetchone()['role_id']
    cursor.execute(
        """INSERT INTO users (name, email, identifier, password_hash, role_id)
           VALUES ('Second HOD', 'second.hod@example.com', 'EMP-HOD-TEST', 'x', %s)""",
        (authority_role,)
    )
    second_hod = cursor.lastrowid
    try:
        cursor.execute("UPDATE building SET authority_id = %s WHERE building_id = %s", (second_hod, building_id))
        db_conn.commit()

        cursor.callproc('run_escalation_check')
        db_conn.commit()

        cursor.execute("SELECT escalated_to FROM escalation_log WHERE complaint_id = %s", (cid,))
        assert cursor.fetchone()['escalated_to'] == second_hod
    finally:
        cursor.execute("UPDATE building SET authority_id = %s WHERE building_id = %s", (original, building_id))
        cursor.execute("DELETE FROM complaint WHERE complaint_id = %s", (cid,))
        cursor.execute("DELETE FROM users WHERE user_id = %s", (second_hod,))
        db_conn.commit()
        cursor.close()


def test_escalation_falls_back_to_admin_without_authority(db_conn):
    """With no active authority the loop must still run and escalate to an admin.

    Regression: the failed SELECT INTO for the authority set the cursor's done flag, so the
    loop used to exit on its first iteration and nothing was escalated.
    """
    cursor = db_conn.cursor(dictionary=True)
    cid, building_id = _overdue_complaint(cursor, db_conn)

    cursor.execute("SELECT building_id, authority_id FROM building")
    buildings = cursor.fetchall()
    cursor.execute(
        """SELECT user_id FROM users WHERE status = 'active'
           AND role_id = (SELECT role_id FROM role WHERE role_name = 'authority')"""
    )
    authorities = [row['user_id'] for row in cursor.fetchall()]
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin')")
    admin_ids = [row['user_id'] for row in cursor.fetchall()]
    try:
        cursor.execute("UPDATE building SET authority_id = NULL")
        for user_id in authorities:
            cursor.execute("UPDATE users SET status = 'inactive' WHERE user_id = %s", (user_id,))
        db_conn.commit()

        cursor.callproc('run_escalation_check')
        db_conn.commit()

        cursor.execute("SELECT escalated_to FROM escalation_log WHERE complaint_id = %s", (cid,))
        row = cursor.fetchone()
        assert row is not None, "Complaint was not escalated"
        assert row['escalated_to'] in admin_ids
    finally:
        for user_id in authorities:
            cursor.execute("UPDATE users SET status = 'active' WHERE user_id = %s", (user_id,))
        for building in buildings:
            cursor.execute("UPDATE building SET authority_id = %s WHERE building_id = %s",
                           (building['authority_id'], building['building_id']))
        cursor.execute("DELETE FROM complaint WHERE complaint_id = %s", (cid,))
        db_conn.commit()
        cursor.close()


def test_status_history_procedure_does_not_edit_existing_rows(db_conn):
    """update_complaint_status must only add history, and must reject a no-op status change"""
    cursor = db_conn.cursor(dictionary=True)
    cid, _ = _overdue_complaint(cursor, db_conn)
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'maintenance_staff') LIMIT 1")
    staff_id = cursor.fetchone()['user_id']
    cursor.execute("SELECT user_id FROM users WHERE role_id = (SELECT role_id FROM role WHERE role_name = 'admin') LIMIT 1")
    admin_id = cursor.fetchone()['user_id']

    cursor.callproc('assign_complaint', [cid, staff_id, admin_id, 'assign remark'])
    cursor.callproc('update_complaint_status', [cid, 'in_progress', staff_id, 'first remark'])
    db_conn.commit()

    with pytest.raises(mysql.connector.Error) as exc:
        cursor.callproc('update_complaint_status', [cid, 'in_progress', admin_id, 'second remark'])
    assert "already in_progress" in str(exc.value)
    db_conn.rollback()

    cursor.execute(
        "SELECT new_status, changed_by, remarks FROM status_history WHERE complaint_id = %s ORDER BY history_id",
        (cid,)
    )
    rows = cursor.fetchall()
    assert [(r['new_status'], r['changed_by'], r['remarks']) for r in rows[-2:]] == [
        ('assigned', admin_id, 'assign remark'),
        ('in_progress', staff_id, 'first remark'),
    ]

    # The session variables must not leak into a later direct statement on this connection
    cursor.execute("SELECT @actor_user_id AS actor, @status_remarks AS remarks")
    leftovers = cursor.fetchone()
    assert leftovers['actor'] is None and leftovers['remarks'] is None

    cursor.execute("DELETE FROM complaint WHERE complaint_id = %s", (cid,))
    db_conn.commit()
    cursor.close()


def test_complaints_per_room_view(db_conn):
    cursor = db_conn.cursor(dictionary=True)
    cursor.execute("SELECT * FROM complaints_per_room LIMIT 1")
    row = cursor.fetchone()
    assert row is not None and row['total_complaints'] >= 1
    cursor.close()

