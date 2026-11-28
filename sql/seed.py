"""
Smart Campus Resource & Complaint Management System
Database Seed Script - Idempotent seed data generation

Run: python seed.py
"""

import os
import sys
import mysql.connector
from datetime import datetime, timedelta
import random
from passlib.hash import bcrypt
from dotenv import load_dotenv

# Load environment variables
load_dotenv()
load_dotenv(os.path.join(os.path.dirname(__file__), "..", ".env"))

# Fixed seed: every reset produces the same demo data, so the demo script stays valid
random.seed(42)

# Database connection parameters
DB_CONFIG = {
    'host': os.environ.get('MYSQL_HOST', 'localhost'),
    'user': os.environ.get('MYSQL_ROOT_USER', 'root'),
    'password': os.environ.get('MYSQL_ROOT_PASSWORD', 'root_password_change_me'),
    'database': os.environ.get('MYSQL_DATABASE', 'campus_complaint_db')
}

# Demo passwords (all users: password123)
DEMO_PASSWORD_HASH = bcrypt.hash('password123')

# Open complaints are created this recently, so the escalation event leaves them alone.
# The oldest possible lifecycle (4 steps of at most 15 minutes) still ends before NOW().
RECENT_OPEN_MIN_MINUTES = 60
RECENT_OPEN_MAX_MINUTES = 360

# The only open complaints past their SLA, to show escalation. High priority: level 1 after
# 48 hours and level 2 after 96, so at 72 hours they stop at level 1 until 24 hours after a reset.
OVERDUE_DEMO_COUNT = 3
OVERDUE_DEMO_AGE_HOURS = 72

def get_connection():
    try:
        return mysql.connector.connect(**DB_CONFIG)
    except mysql.connector.Error as err:
        if DB_CONFIG.get('password'):
            # Try with empty password as last resort
            try:
                cfg = DB_CONFIG.copy()
                cfg['password'] = ''
                return mysql.connector.connect(**cfg)
            except Exception:
                pass
        raise err

def clear_data(cursor):
    """Clear existing data in reverse dependency order"""
    print("Clearing existing data...")
    cursor.execute("SET FOREIGN_KEY_CHECKS = 0;")
    tables = [
        'audit_log', 'escalation_log', 'feedback', 'status_history',
        'assignment', 'complaint', 'device_token', 'asset', 'faculty',
        'room', 'floor', 'building', 'users'
    ]
    for table in tables:
        # Table names come from the fixed list above; TRUNCATE also restarts AUTO_INCREMENT
        cursor.execute(f"TRUNCATE TABLE {table}")
    cursor.execute("SET FOREIGN_KEY_CHECKS = 1;")
    print("Data cleared.")

def stamp_history(cursor, complaint_id, changed_by, changed_at, remarks):
    """Backdate the status_history row the trigger just wrote (seed data only, runs as root)."""
    cursor.execute(
        """UPDATE status_history SET changed_by = %s, changed_at = %s, remarks = %s
           WHERE complaint_id = %s ORDER BY history_id DESC LIMIT 1""",
        (changed_by, changed_at, remarks, complaint_id)
    )

def lifecycle_gap(is_recent, min_hours, max_hours):
    """Time until a complaint's next status change: minutes if recent, so it never lands in the future."""
    if is_recent:
        return timedelta(minutes=random.randint(5, 15))
    return timedelta(hours=random.randint(min_hours, max_hours))

def seed_buildings_floors_rooms(cursor):
    """Seed buildings, floors, and rooms"""
    print("Seeding buildings, floors, and rooms...")

    buildings_data = [
        ('Laboratory Building', 3, True),
        ('Classroom Building', 5, False),
        ('Staff Room Building', 4, True),
    ]

    cursor.executemany(
        "INSERT INTO building (name, total_floors, has_lift) VALUES (%s, %s, %s)",
        buildings_data
    )

    # Get building IDs
    cursor.execute("SELECT building_id, name FROM building ORDER BY building_id")
    buildings = {name: bid for bid, name in cursor.fetchall()}

    # Seed floors
    floors = []
    for building_name, (_, total_floors, _) in zip(buildings.keys(), buildings_data):
        building_id = buildings[building_name]
        for floor_no in range(total_floors):
            cursor.execute(
                "INSERT INTO floor (building_id, floor_no) VALUES (%s, %s)",
                (building_id, floor_no)
            )
            floors.append((building_id, floor_no, cursor.lastrowid))

    # Seed rooms (will add incharge_id after creating faculty)
    rooms = []

    # Laboratory Building - 16 labs + washrooms + lift
    lab_building_floors = [f for f in floors if f[0] == buildings['Laboratory Building']]
    # Named by number, as on the college's lab table; labs 15 and 16 are the PG labs
    lab_names = [f"Lab {n}" for n in range(1, 15)] + ['PG Lab 15', 'PG Lab 16']
    # Labs per floor: L1-L4 ground, L5-L10 first, L11-L14 and PG labs L15-L16 second
    labs_per_floor = {0: 4, 1: 6, 2: 6}

    lab_idx = 0
    for _, floor_no, floor_id in lab_building_floors[:3]:
        # Labs
        for _ in range(labs_per_floor[floor_no]):
            room_no = f"L{lab_idx + 1}"
            cursor.execute(
                "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
                (floor_id, room_no, lab_names[lab_idx], 'lab', random.randint(30, 60))
            )
            rooms.append(('lab', cursor.lastrowid, lab_names[lab_idx]))
            lab_idx += 1
        # Washrooms
        cursor.execute(
            "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
            (floor_id, f"L{floor_no}WR", "Washroom", 'washroom', None)
        )
        # Staircase
        cursor.execute(
            "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
            (floor_id, f"L{floor_no}ST", "Staircase", 'staircase', None)
        )

    # Lift
    cursor.execute(
        "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
        (lab_building_floors[0][2], 'L-LIFT', 'Lift', 'lift', 10)
    )

    # Classroom Building - 20 classrooms: 001-004 on the ground floor up to 401-404 on the 4th
    classroom_building_floors = [f for f in floors if f[0] == buildings['Classroom Building']]
    for _, floor_no, floor_id in classroom_building_floors:
        for i in range(1, 5):
            room_no = f"{floor_no}{i:02d}"
            name = f"Classroom {room_no}"
            cursor.execute(
                "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
                (floor_id, room_no, name, 'classroom', random.randint(40, 80))
            )
            rooms.append(('classroom', cursor.lastrowid, name))
        # Washrooms
        cursor.execute(
            "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
            (floor_id, f"C{floor_no}WR", "Washroom", 'washroom', None)
        )
        # Staircase
        cursor.execute(
            "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
            (floor_id, f"C{floor_no}ST", "Staircase", 'staircase', None)
        )

    # Staff Room Building - HOD office and office room on the ground floor, one staff room
    # on each floor above, plus washrooms, staircases and a lift
    staff_building_floors = [f for f in floors if f[0] == buildings['Staff Room Building']]
    for _, floor_no, floor_id in staff_building_floors:
        if floor_no == 0:
            areas = [('S-HOD', 'HOD Office', 'office', 4), ('S-OFF', 'Office Room', 'office', 10)]
        else:
            areas = [(f"S{floor_no}", 'Staff Room', 'staffroom', random.randint(6, 12))]
        for room_no, name, room_type, capacity in areas:
            cursor.execute(
                "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
                (floor_id, room_no, name, room_type, capacity)
            )
            rooms.append((room_type, cursor.lastrowid, name))
        # Washrooms
        cursor.execute(
            "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
            (floor_id, f"S{floor_no}WR", "Washroom", 'washroom', None)
        )
        # Staircase
        cursor.execute(
            "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
            (floor_id, f"S{floor_no}ST", "Staircase", 'staircase', None)
        )

    # Lift
    cursor.execute(
        "INSERT INTO room (floor_id, room_no, name, type, capacity) VALUES (%s, %s, %s, %s, %s)",
        (staff_building_floors[0][2], 'S-LIFT', 'Lift', 'lift', 10)
    )

    print(f"Created {len(buildings)} buildings, {len(floors)} floors, and rooms.")
    return buildings, rooms

def seed_users(cursor):
    """Seed users with different roles"""
    print("Seeding users...")

    # Get role IDs
    cursor.execute("SELECT role_id, role_name FROM role")
    roles = {name: rid for rid, name in cursor.fetchall()}

    users_data = [
        # Admin
        ('Admin User', 'admin@rvce.edu.in', 'ADMIN001', DEMO_PASSWORD_HASH, roles['admin'], 'active'),

        # Authority (HOD)
        ('Dr. Rajesh Kumar', 'hod.cse@rvce.edu.in', 'EMP-HOD-001', DEMO_PASSWORD_HASH, roles['authority'], 'active'),

        # Maintenance Staff
        ('Ramesh Electrician', 'ramesh.m@rvce.edu.in', 'EMP-M-001', DEMO_PASSWORD_HASH, roles['maintenance_staff'], 'active'),
        ('Suresh Plumber', 'suresh.m@rvce.edu.in', 'EMP-M-002', DEMO_PASSWORD_HASH, roles['maintenance_staff'], 'active'),
        ('Kumar Technician', 'kumar.m@rvce.edu.in', 'EMP-M-003', DEMO_PASSWORD_HASH, roles['maintenance_staff'], 'active'),

        # Faculty
        ('Dr. Priya Sharma', 'priya.sharma@rvce.edu.in', 'EMP-F-001', DEMO_PASSWORD_HASH, roles['faculty'], 'active'),
        ('Prof. Ankit Verma', 'ankit.verma@rvce.edu.in', 'EMP-F-002', DEMO_PASSWORD_HASH, roles['faculty'], 'active'),
        ('Dr. Meera Patel', 'meera.patel@rvce.edu.in', 'EMP-F-003', DEMO_PASSWORD_HASH, roles['faculty'], 'active'),
        ('Prof. Vikram Singh', 'vikram.singh@rvce.edu.in', 'EMP-F-004', DEMO_PASSWORD_HASH, roles['faculty'], 'active'),
        ('Dr. Kavita Nair', 'kavita.nair@rvce.edu.in', 'EMP-F-005', DEMO_PASSWORD_HASH, roles['faculty'], 'active'),
        ('Prof. Arun Reddy', 'arun.reddy@rvce.edu.in', 'EMP-F-006', DEMO_PASSWORD_HASH, roles['faculty'], 'active'),

        # Students
        ('Rahul Krishnan', 'rahul.k@rvce.edu.in', '1RV21CS001', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Sneha Agarwal', 'sneha.a@rvce.edu.in', '1RV21CS002', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Arjun Mehta', 'arjun.m@rvce.edu.in', '1RV21CS003', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Divya Iyer', 'divya.i@rvce.edu.in', '1RV21CS004', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Karthik Rao', 'karthik.r@rvce.edu.in', '1RV21CS005', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Priyanka Nambiar', 'priyanka.n@rvce.edu.in', '1RV21CS006', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Siddharth Joshi', 'siddharth.j@rvce.edu.in', '1RV21CS007', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Anjali Menon', 'anjali.m@rvce.edu.in', '1RV21CS008', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Rohan Bhat', 'rohan.b@rvce.edu.in', '1RV21CS009', DEMO_PASSWORD_HASH, roles['student'], 'active'),
        ('Neha Desai', 'neha.d@rvce.edu.in', '1RV21CS010', DEMO_PASSWORD_HASH, roles['student'], 'active'),
    ]

    cursor.executemany(
        "INSERT INTO users (name, email, identifier, password_hash, role_id, status) VALUES (%s, %s, %s, %s, %s, %s)",
        users_data
    )

    # Get user IDs
    cursor.execute("SELECT user_id, identifier, role_id FROM users ORDER BY user_id")
    users = {identifier: (uid, rid) for uid, identifier, rid in cursor.fetchall()}

    print(f"Created {len(users)} users.")
    return users, roles

def seed_faculty_and_update_rooms(cursor, users, roles, rooms):
    """Seed faculty table and update room in-charges"""
    print("Seeding faculty and assigning room in-charges...")

    # Get staff room IDs
    cursor.execute("SELECT room_id, name FROM room WHERE type='staffroom' ORDER BY room_id")
    staff_rooms = list(cursor.fetchall())

    # Get lab room IDs
    cursor.execute("SELECT room_id, name FROM room WHERE type='lab' ORDER BY room_id")
    lab_rooms = list(cursor.fetchall())

    faculty_identifiers = [
        'EMP-F-001', 'EMP-F-002', 'EMP-F-003',
        'EMP-F-004', 'EMP-F-005', 'EMP-F-006'
    ]

    designations = ['Professor', 'Associate Professor', 'Assistant Professor']

    for i, emp_id in enumerate(faculty_identifiers):
        user_id = users[emp_id][0]
        # One staff room per floor, so faculty share them
        staffroom_id = staff_rooms[i % len(staff_rooms)][0] if staff_rooms else None
        designation = designations[i % len(designations)]

        cursor.execute(
            "INSERT INTO faculty (user_id, designation, staffroom_id) VALUES (%s, %s, %s)",
            (user_id, designation, staffroom_id)
        )

    # Assign lab in-charges (first 6 faculty members)
    for i, (lab_room_id, lab_name) in enumerate(lab_rooms[:6]):
        faculty_user_id = users[faculty_identifiers[i]][0]
        cursor.execute(
            "UPDATE room SET incharge_id = %s WHERE room_id = %s",
            (faculty_user_id, lab_room_id)
        )

    # The seeded HOD is the escalation authority for every building
    cursor.execute("UPDATE building SET authority_id = %s", (users['EMP-HOD-001'][0],))

    print(f"Created {len(faculty_identifiers)} faculty records and assigned in-charges.")

def seed_assets(cursor):
    """Seed assets in rooms"""
    print("Seeding assets...")

    # Get room IDs by type
    cursor.execute("SELECT room_id, type, name FROM room WHERE type IN ('lab', 'classroom', 'staffroom', 'office', 'washroom', 'lift')")
    rooms = cursor.fetchall()

    asset_templates = {
        'lab': [
            ('Projector', 'equipment', 10),
            ('Desktop PC', 'equipment', 30),
            ('Whiteboard', 'furniture', 5),
            ('Ceiling Fan', 'electrical', 5),
            ('LED Light', 'electrical', 8),
            ('Network Switch', 'network', 3),
            ('Network Point', 'network', 30),
            ('Bench', 'furniture', 15),
            ('AC Unit', 'electrical', 2),
        ],
        'classroom': [
            ('Projector', 'equipment', 3),
            ('Whiteboard', 'furniture', 2),
            ('Ceiling Fan', 'electrical', 4),
            ('LED Light', 'electrical', 6),
            ('Network Point', 'network', 2),
            ('Bench', 'furniture', 20),
        ],
        'staffroom': [
            ('AC Unit', 'electrical', 2),
            ('Ceiling Fan', 'electrical', 3),
            ('LED Light', 'electrical', 4),
            ('Network Point', 'network', 6),
            ('Desk', 'furniture', 6),
        ],
        'office': [
            ('AC Unit', 'electrical', 1),
            ('Ceiling Fan', 'electrical', 2),
            ('LED Light', 'electrical', 4),
            ('Network Point', 'network', 3),
            ('Desktop PC', 'equipment', 2),
            ('Printer', 'equipment', 1),
            ('Desk', 'furniture', 3),
        ],
        'washroom': [
            ('Tap', 'plumbing', 3),
            ('Flush', 'plumbing', 2),
            ('LED Light', 'electrical', 2),
            ('Exhaust Fan', 'electrical', 1),
        ],
        'lift': [
            ('Lift Motor', 'equipment', 1),
            ('LED Light', 'electrical', 2),
            ('Exhaust Fan', 'electrical', 1),
        ],
    }

    base_date = datetime.now() - timedelta(days=365*3)  # 3 years ago

    assets_inserted = 0
    for room_id, room_type, room_name in rooms:
        if room_type not in asset_templates:
            continue

        for asset_name, category, max_count in asset_templates[room_type]:
            count = random.randint(1, max_count) if max_count > 1 else 1
            for i in range(count):
                installation_date = base_date + timedelta(days=random.randint(0, 730))
                # 10% chance of faulty asset
                working_status = 'faulty' if random.random() < 0.1 else 'working'

                full_name = f"{asset_name} {i+1}" if count > 1 else asset_name
                cursor.execute(
                    "INSERT INTO asset (room_id, name, category, installation_date, working_status) VALUES (%s, %s, %s, %s, %s)",
                    (room_id, full_name, category, installation_date.date(), working_status)
                )
                assets_inserted += 1

    print(f"Created {assets_inserted} assets.")

def seed_complaints(cursor, users, roles):
    """Seed complaints: resolved and closed are historical, open ones are recent except a few overdue"""
    print("Seeding complaints...")

    # Get relevant IDs
    cursor.execute("SELECT user_id FROM users WHERE role_id = %s", (roles['student'],))
    student_ids = [row[0] for row in cursor.fetchall()]

    cursor.execute("SELECT user_id FROM users WHERE role_id = %s", (roles['faculty'],))
    faculty_ids = [row[0] for row in cursor.fetchall()]

    cursor.execute("SELECT user_id FROM users WHERE role_id = %s", (roles['maintenance_staff'],))
    staff_ids = [row[0] for row in cursor.fetchall()]

    cursor.execute("SELECT user_id FROM users WHERE role_id = %s", (roles['admin'],))
    admin_id = cursor.fetchone()[0]

    cursor.execute("SELECT user_id FROM users WHERE role_id = %s", (roles['authority'],))
    authority_id = cursor.fetchone()[0]

    cursor.execute("SELECT category_id, name FROM complaint_category")
    categories = {name: cid for cid, name in cursor.fetchall()}

    cursor.execute("SELECT room_id FROM room WHERE type IN ('lab', 'classroom')")
    room_ids = [row[0] for row in cursor.fetchall()]

    cursor.execute("SELECT asset_id, room_id, name, category FROM asset")
    assets = cursor.fetchall()

    # Sample complaint descriptions by category
    complaint_templates = {
        'electrical': [
            'LED lights flickering constantly',
            'Ceiling fan not working',
            'AC not cooling properly',
            'Power socket sparking',
            'Projector not turning on',
        ],
        'network': [
            'Network point not working',
            'WiFi connectivity issues',
            'Ethernet cable damaged',
            'No internet access',
        ],
        'furniture': [
            'Broken bench needs repair',
            'Whiteboard marker holder missing',
            'Desk drawer stuck',
            'Chair leg broken',
        ],
        'plumbing': [
            'Tap leaking water',
            'Flush not working',
            'Water pressure very low',
            'Washroom floor flooded',
        ],
        'equipment': [
            'Projector display blurry',
            'Desktop PC not booting',
            'Keyboard keys not responding',
            'Mouse not working',
        ],
        'cleaning': [
            'Washroom needs cleaning',
            'Floor tiles dirty',
            'Dustbin overflowing',
            'Cobwebs in corners',
        ],
    }

    # Create 60 complaints with varied lifecycle states
    complaint_states = [
        # 15 closed complaints (happy path)
        *[('closed', True, True) for _ in range(15)],
        # 8 resolved (awaiting feedback)
        *[('resolved', False, False) for _ in range(8)],
        # 10 in_progress
        *[('in_progress', False, False) for _ in range(10)],
        # 12 assigned
        *[('assigned', False, False) for _ in range(12)],
        # 5 registered (not yet assigned)
        *[('registered', False, False) for _ in range(5)],
        # 5 reopened (feedback rejected)
        *[('reopened', True, False) for _ in range(5)],
        # Overdue high-priority (the escalation demo), first IDs after the reopened ones
        *[('assigned', False, False, True) for _ in range(OVERDUE_DEMO_COUNT)],
        # Ordinary assigned, keeping the total at 60 so the IDs in the demo script stay valid
        *[('assigned', False, False) for _ in range(5 - OVERDUE_DEMO_COUNT)],
    ]

    base_time = datetime.now()

    for i, state_info in enumerate(complaint_states):
        target_status = state_info[0]
        has_feedback = state_info[1]
        is_closed = state_info[2]
        is_overdue_demo = len(state_info) > 3 and state_info[3]
        is_recent_open = target_status not in ('resolved', 'closed') and not is_overdue_demo

        # Select reporter (students or faculty)
        reporter_id = random.choice(student_ids + faculty_ids)

        # Select room and potentially an asset
        room_id = random.choice(room_ids)
        room_assets = [a for a in assets if a[1] == room_id]

        # 70% chance to select a specific asset
        asset_id = None
        category_name = random.choice(list(complaint_templates.keys()))

        if room_assets and random.random() < 0.7:
            asset_id, _, asset_name, asset_category = random.choice(room_assets)
            # Match category to asset category when possible
            if asset_category in complaint_templates:
                category_name = asset_category

        category_id = categories[category_name]
        description = random.choice(complaint_templates[category_name])

        # Add asset name to description if asset selected
        if asset_id:
            cursor.execute("SELECT name FROM asset WHERE asset_id = %s", (asset_id,))
            asset_name = cursor.fetchone()[0]
            description = f"{asset_name}: {description}"

        # Priority distribution
        if is_overdue_demo:
            priority = 'high'
            created_at = base_time - timedelta(hours=OVERDUE_DEMO_AGE_HOURS)
        else:
            priority = random.choices(['low', 'medium', 'high'], weights=[0.3, 0.5, 0.2])[0]
            # Vary creation time based on status
            if target_status == 'closed':
                created_at = base_time - timedelta(days=random.randint(10, 60))
            elif target_status == 'resolved':
                created_at = base_time - timedelta(days=random.randint(2, 10))
            else:  # still open: must not be past its SLA, or the event escalates it
                created_at = base_time - timedelta(
                    minutes=random.randint(RECENT_OPEN_MIN_MINUTES, RECENT_OPEN_MAX_MINUTES))

        # Manually insert with triggers disabled temporarily would be complex
        # Instead, use a different approach: insert as registered, then update
        cursor.execute(
            """INSERT INTO complaint
               (reporter_id, room_id, asset_id, category_id, description, priority, status, created_at, updated_at)
               VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)""",
            (reporter_id, room_id, asset_id, category_id, description, priority, 'registered', created_at, created_at)
        )
        complaint_id = cursor.lastrowid
        stamp_history(cursor, complaint_id, reporter_id, created_at, 'Complaint created')

        # Build lifecycle based on target status.
        # Each UPDATE fires the trigger that writes status_history; stamp_history then backdates it.
        if target_status != 'registered':
            # Assign to staff
            staff_id = random.choice(staff_ids)
            assigned_at = created_at + lifecycle_gap(is_recent_open, 1, 6)
            cursor.execute(
                """INSERT INTO assignment (complaint_id, staff_id, assigned_by, assigned_at, remarks, is_active)
                   VALUES (%s, %s, %s, %s, %s, %s)""",
                (complaint_id, staff_id, admin_id, assigned_at, 'Assigned to maintenance staff', True)
            )

            cursor.execute(
                "UPDATE complaint SET status = 'assigned', updated_at = %s WHERE complaint_id = %s",
                (assigned_at, complaint_id)
            )
            stamp_history(cursor, complaint_id, admin_id, assigned_at, 'Assigned to staff')

        if target_status in ('in_progress', 'resolved', 'closed', 'reopened'):
            # Move to in_progress
            in_progress_at = assigned_at + lifecycle_gap(is_recent_open, 2, 12)
            cursor.execute(
                "UPDATE complaint SET status = 'in_progress', updated_at = %s WHERE complaint_id = %s",
                (in_progress_at, complaint_id)
            )
            stamp_history(cursor, complaint_id, staff_id, in_progress_at, 'Work started')

        if target_status in ('resolved', 'closed', 'reopened'):
            # Move to resolved
            resolved_at = in_progress_at + lifecycle_gap(is_recent_open, 4, 48)
            cursor.execute(
                "UPDATE complaint SET status = 'resolved', updated_at = %s WHERE complaint_id = %s",
                (resolved_at, complaint_id)
            )
            stamp_history(cursor, complaint_id, staff_id, resolved_at, 'Issue fixed')

        if has_feedback:
            # Add feedback
            feedback_at = resolved_at + lifecycle_gap(is_recent_open, 1, 24)
            rating = random.randint(3, 5) if is_closed else random.randint(1, 3)
            comment = "Issue resolved satisfactorily" if is_closed else "Issue not fully resolved"

            cursor.execute(
                """INSERT INTO feedback (complaint_id, rating, comment, given_at)
                   VALUES (%s, %s, %s, %s)""",
                (complaint_id, rating, comment, feedback_at)
            )

            if is_closed:
                # Close complaint. The trigger sets closed_at = NOW() on the transition, so the
                # historical closed_at needs a second UPDATE or resolution times would be wrong.
                cursor.execute(
                    "UPDATE complaint SET status = 'closed' WHERE complaint_id = %s",
                    (complaint_id,)
                )
                stamp_history(cursor, complaint_id, reporter_id, feedback_at, 'Feedback accepted')
                cursor.execute(
                    "UPDATE complaint SET closed_at = %s WHERE complaint_id = %s",
                    (feedback_at, complaint_id)
                )
            else:
                # Reopen complaint
                cursor.execute(
                    "UPDATE complaint SET status = 'reopened', updated_at = %s WHERE complaint_id = %s",
                    (feedback_at, complaint_id)
                )
                stamp_history(cursor, complaint_id, reporter_id, feedback_at, 'Feedback rejected, needs rework')

        # Create some recurring faults (same asset, multiple complaints)
        if i < 10 and asset_id and random.random() < 0.5:
            # Create 2 more complaints for same asset
            for j in range(2):
                days_offset = random.randint(10, 30) * (j + 1)
                recur_created_at = created_at - timedelta(days=days_offset)
                recur_reporter_id = random.choice(student_ids + faculty_ids)

                cursor.execute(
                    """INSERT INTO complaint
                       (reporter_id, room_id, asset_id, category_id, description, priority, status, created_at, updated_at, closed_at)
                       VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)""",
                    (recur_reporter_id, room_id, asset_id, category_id, description + f" (recurrence {j+1})",
                     priority, 'closed', recur_created_at, recur_created_at + timedelta(days=2),
                     recur_created_at + timedelta(days=2))
                )

    print(f"Created complaints with varied lifecycle states.")

def main():
    """Main seed function"""
    print("=" * 60)
    print("Smart Campus Complaint Management System - Database Seed")
    print("=" * 60)

    conn = None
    cursor = None
    try:
        conn = get_connection()
        cursor = conn.cursor()

        # Clear existing data
        clear_data(cursor)

        # Seed data in order
        buildings, rooms = seed_buildings_floors_rooms(cursor)
        users, roles = seed_users(cursor)
        seed_faculty_and_update_rooms(cursor, users, roles, rooms)
        seed_assets(cursor)
        seed_complaints(cursor, users, roles)

        # Commit all changes
        conn.commit()

        print("\n" + "=" * 60)
        print("Database seeding completed successfully!")
        print("=" * 60)
        print("\nDemo Credentials (all passwords: password123):")
        print("-" * 60)
        print("Admin:       admin@rvce.edu.in / password123")
        print("Authority:   hod.cse@rvce.edu.in / password123")
        print("Staff:       ramesh.m@rvce.edu.in / password123")
        print("Faculty:     priya.sharma@rvce.edu.in / password123")
        print("Student:     rahul.k@rvce.edu.in / password123")
        print("=" * 60)

    except mysql.connector.Error as err:
        print(f"Database error: {err}")
        if conn:
            conn.rollback()
        sys.exit(1)
    except Exception as e:
        print(f"Error: {e}")
        if conn:
            conn.rollback()
        sys.exit(1)
    finally:
        if cursor:
            cursor.close()
        if conn:
            conn.close()

if __name__ == '__main__':
    main()
