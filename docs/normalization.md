# Database Normalization

## Smart Campus Resource & Complaint Management System

This document demonstrates the step-by-step normalization process from an unnormalized relation to Third Normal Form (3NF).

---

## Starting Point: Unnormalized Relation

### Consolidated Complaint Relation

Consider a typical complaint record with all information in one relation:

**COMPLAINT_RECORD** (
    complaint_id,
    complaint_description,
    complaint_priority,
    complaint_status,
    complaint_created_at,
    reporter_name,
    reporter_email,
    reporter_usn,
    reporter_role,
    building_name,
    building_floors,
    building_has_lift,
    floor_number,
    room_number,
    room_name,
    room_type,
    room_capacity,
    incharge_name,
    incharge_email,
    {asset_name, asset_category, asset_status}*,  -- Repeating group: multiple assets per room
    {photo_filename, photo_uploaded_by, photo_timestamp}*,  -- Repeating group: multiple photos
    assigned_staff_name,
    assigned_staff_email,
    assigned_at,
    assignment_remarks,
    {history_old_status, history_new_status, history_changed_at, history_changed_by}*,  -- Repeating group
    feedback_rating,
    feedback_comment,
    feedback_given_at
)

### Problems with Unnormalized Data
1. **Repeating Groups**: Multiple assets per room, multiple photos per complaint, multiple status changes
2. **Redundancy**: Building and room data repeated for every complaint
3. **Update Anomalies**: Changing a building name requires updating all complaints
4. **Insert Anomalies**: Cannot add a building without a complaint
5. **Delete Anomalies**: Deleting last complaint loses building information

---

## Step 1: First Normal Form (1NF)

**Goal**: Eliminate repeating groups and ensure atomic values.

### 1NF Rules
1. Each cell contains a single (atomic) value
2. Each record is unique (has a primary key)
3. No repeating groups or arrays

### Functional Dependencies Identified

```
FD1:  complaint_id → complaint_description, complaint_priority, complaint_status, 
                      complaint_created_at, reporter_id, room_id, category_id
FD2:  reporter_id → reporter_name, reporter_email, reporter_usn, reporter_role
FD3:  building_id → building_name, building_floors, building_has_lift
FD4:  floor_id → building_id, floor_number
FD5:  room_id → floor_id, room_number, room_name, room_type, room_capacity, incharge_id
FD6:  asset_id → room_id, asset_name, asset_category, asset_status
FD7:  assignment_id → complaint_id, staff_id, assigned_by, assigned_at, remarks, is_active
FD8:  history_id → complaint_id, old_status, new_status, changed_by, changed_at, remarks
FD9:  attachment_id → complaint_id, photo_filename, uploaded_by, timestamp
FD10: feedback_id → complaint_id, rating, comment, given_at
FD11: incharge_id → incharge_name, incharge_email
```

### 1NF Decomposition

After removing repeating groups, we have:

**COMPLAINT** (complaint_id, description, priority, status, created_at, reporter_id, room_id, asset_id, category_id)
- Primary Key: complaint_id

**USERS** (user_id, name, email, identifier, role, password_hash, status)
- Primary Key: user_id
- Unique: email, identifier

**BUILDING** (building_id, name, total_floors, has_lift)
- Primary Key: building_id

**FLOOR** (floor_id, building_id, floor_no)
- Primary Key: floor_id
- Unique: (building_id, floor_no)

**ROOM** (room_id, floor_id, room_no, name, type, capacity, incharge_id)
- Primary Key: room_id
- Unique: (floor_id, room_no)

**ASSET** (asset_id, room_id, name, category, installation_date, working_status)
- Primary Key: asset_id

**ASSIGNMENT** (assignment_id, complaint_id, staff_id, assigned_by, assigned_at, remarks, is_active)
- Primary Key: assignment_id

**STATUS_HISTORY** (history_id, complaint_id, old_status, new_status, changed_by, changed_at, remarks)
- Primary Key: history_id

**ATTACHMENT_METADATA** (attachment_id, complaint_id, filename, uploaded_by, timestamp, kind, storage_path)
- Primary Key: attachment_id
- Stored in MongoDB

**FEEDBACK** (feedback_id, complaint_id, rating, comment, given_at)
- Primary Key: feedback_id
- Unique: complaint_id (one-to-one relationship)

---

## Step 2: Second Normal Form (2NF)

**Goal**: Remove partial dependencies (no non-key attribute depends on part of a composite key).

### Analysis

Looking at our 1NF tables:

1. **COMPLAINT**: Primary key is complaint_id (single attribute), so no partial dependencies possible ✓
2. **USERS**: Single-attribute PK ✓
3. **BUILDING**: Single-attribute PK ✓
4. **FLOOR**: Single-attribute PK ✓ (though we have a composite UNIQUE constraint on (building_id, floor_no))
5. **ROOM**: Single-attribute PK ✓
6. **ASSET**: Single-attribute PK ✓
7. **ASSIGNMENT**: Single-attribute PK ✓

### Composite Key Analysis

For tables with composite keys or candidate keys:

**ASSIGNMENT** could theoretically have a composite key (complaint_id, staff_id, assigned_at) for uniqueness, but we use a surrogate key (assignment_id) and add is_active flag. This design:
- Eliminates partial dependencies
- Supports reassignment history
- Already in 2NF

**FLOOR** has a composite unique constraint (building_id, floor_no) but uses floor_id as PK:
- building_id → building properties (not in this table) ✓
- floor_no depends on the full key (building_id, floor_no) ✓
- Already in 2NF

**ROOM** has a composite unique constraint (floor_id, room_no) but uses room_id as PK:
- Similar reasoning as FLOOR
- Already in 2NF

### Additional Tables for 2NF

We need to separate some attributes that were overlooked:

**FACULTY** (user_id, designation, staffroom_id)
- Primary Key: user_id (also FK to USERS)
- This is a specialization of USERS for faculty-specific attributes
- Eliminates nulls in USERS for non-faculty users

**DEVICE_TOKEN** (token_id, user_id, token, platform, updated_at)
- Primary Key: token_id
- Unique: (user_id, token)
- One user can have multiple device tokens (multi-device support)
- Keeps USERS in 1NF (no repeating groups)

**ROLE** (role_id, role_name)
- Primary Key: role_id
- Extracted from USERS to avoid redundancy

**COMPLAINT_CATEGORY** (category_id, name)
- Primary Key: category_id
- Extracted to normalize complaint categories

### 2NF Result

All tables now have:
1. Single-attribute primary keys (surrogate keys)
2. No partial dependencies
3. All non-key attributes depend on the entire primary key

---

## Step 3: Third Normal Form (3NF)

**Goal**: Remove transitive dependencies (no non-key attribute depends on another non-key attribute).

### Transitive Dependency Analysis

**Definition**: A → B → C where A is the key, then C has a transitive dependency on A through B.

Let's examine each table:

#### COMPLAINT
- complaint_id → room_id, and room_id → floor_id → building_id

COMPLAINT stores only room_id. It does not store floor_id or building_id, because those would depend on room_id, which is not a key of COMPLAINT, and that would be a transitive dependency. They are reached with joins instead (`complaint_detail_v` does this).

**Verdict**: No violation.

#### USERS
- user_id → role_id → role_name

**Solution**: Extract ROLE table (already done in 2NF)
- USERS now stores only role_id (FK)
- Role properties are in ROLE table

**After**: USERS (user_id, name, email, identifier, password_hash, role_id, status) ✓

#### BUILDING, FLOOR, ROOM
- room_id → floor_id → building_id

Each foreign key represents a direct relationship:
- Room is located on a floor (direct)
- Floor is in a building (direct)

These are legitimate hierarchical relationships, not transitive dependencies.

**Verdict**: No violation.

#### ASSET
- asset_id → room_id (direct relationship)
- No transitive dependencies

#### ASSIGNMENT
- assignment_id → complaint_id, staff_id, assigned_by

All are direct relationships:
- Assignment is for a specific complaint
- Assignment is to a specific staff member
- Assignment was made by a specific admin/authority

**Verdict**: No violation.

#### STATUS_HISTORY
- history_id → complaint_id, changed_by

Direct relationships, no transitive dependencies.

#### FEEDBACK
- feedback_id → complaint_id

Direct one-to-one relationship, no transitive dependencies.

#### ESCALATION_LOG
- escalation_id → complaint_id, escalated_to

Direct relationships, no transitive dependencies.

### Additional Normalization: ESCALATION_POLICY

**Original**: Escalation time limits could be hard-coded or stored in COMPLAINT
**Problem**: Changing escalation policy requires code changes or updating many rows
**Solution**: Create ESCALATION_POLICY table

**ESCALATION_POLICY** (priority, max_hours)
- Primary Key: priority
- Configurable escalation thresholds
- Eliminates hard-coded business rules

---

## Final 3NF Schema

### Core Tables

1. **building** (building_id, name, total_floors, has_lift, authority_id, created_at)
2. **floor** (floor_id, building_id, floor_no, created_at)
3. **room** (room_id, floor_id, room_no, name, type, capacity, incharge_id, created_at)
4. **asset** (asset_id, room_id, name, category, installation_date, working_status, created_at)

### User Tables

5. **role** (role_id, role_name)
6. **users** (user_id, name, email, identifier, password_hash, role_id, status, created_at)
7. **faculty** (user_id, designation, staffroom_id)
8. **device_token** (token_id, user_id, token, platform, updated_at)

### Complaint Tables

9. **complaint_category** (category_id, name)
10. **complaint** (complaint_id, reporter_id, room_id, asset_id, category_id, description, priority, status, escalation_level, created_at, updated_at, closed_at)
11. **assignment** (assignment_id, complaint_id, staff_id, assigned_by, assigned_at, remarks, is_active)
12. **status_history** (history_id, complaint_id, old_status, new_status, changed_by, changed_at, remarks)
13. **feedback** (feedback_id, complaint_id, rating, comment, given_at)

### Policy & Audit Tables

14. **escalation_policy** (priority, max_hours)
15. **escalation_log** (escalation_id, complaint_id, level, escalated_at, escalated_to)
16. **audit_log** (audit_id, user_id, action, entity, entity_id, at)

### MongoDB Collections (Non-relational, but normalized concepts)

17. **activity_logs** (user_id, action, entity, entity_id, details, ts)
18. **attachment_metadata** (complaint_id, kind, filename, original_name, size, mime, storage_path, uploaded_by, ts)
19. **notification_log** (user_id, complaint_id, title, message, type, read, ts, plus delivery fields)
20. **nlp_results** (user_id, complaint_id, text, predicted_category, confidence, suggested_priority, detected_room, detected_asset, ts)

---

## Normalization Benefits Achieved

### 1. Elimination of Redundancy
- Building information stored once, referenced by floors
- Room information stored once, referenced by complaints
- User information stored once, referenced everywhere needed

### 2. Update Anomaly Prevention
- Changing a building name: update one row in building table
- Changing user information: update one row in users table
- No risk of inconsistent data

### 3. Insert Anomaly Prevention
- Can add buildings without complaints
- Can add users without complaints
- Can add rooms without assets

### 4. Delete Anomaly Prevention
- Deleting a complaint doesn't delete building/room data
- Deleting a user doesn't delete their role
- Foreign key constraints with proper ON DELETE rules preserve data integrity

### 5. Data Integrity
- Referential integrity enforced by foreign keys
- No duplicate data to get out of sync
- Atomic transactions ensure consistency

### 6. Query Efficiency
- Proper indexing on foreign keys
- Views pre-join frequently accessed data
- Normalized structure supports efficient JOINs

---

## Verification: Is the Schema in 3NF?

✅ **1NF**: All tables have atomic values, no repeating groups, unique primary keys  
✅ **2NF**: No partial dependencies (all PKs are single attributes)  
✅ **3NF**: No transitive dependencies (all non-key attributes depend only on the PK)  

### Beyond 3NF

The project targets 3NF. The tables also look to be in BCNF, because the only non-primary determinants are declared candidate keys (`users.email`, `users.identifier`, `(building_id, floor_no)`, `(floor_id, room_no)`, `feedback.complaint_id`). We have not formally proved 4NF or 5NF and do not claim them.

---

## Trade-offs and Practical Considerations

### Deliberately Stored Derived Values
These do not break 3NF (each still depends only on its own primary key), but they could be computed from other tables and are kept for practical reasons:
- `complaint.status` is the latest `status_history.new_status`. Kept so the current state is a fast indexed lookup, and triggers maintain the history alongside it.
- `complaint.escalation_level` is the highest `escalation_log.level`. Kept because the escalation formula reads it for every open complaint.
- `building.total_floors` could be counted from `floor`. It is seed data describing the building and is not kept in sync automatically.

Analytics are not stored at all: views compute them on demand.

### View Layer for Complex Queries
- `complaint_detail_v`: Joins complaint with all related entities for API
- `open_complaints_by_building`: Aggregated statistics, computed on demand
- `staff_workload`: Staff metrics computed on demand
- `complaints_per_room`: Complaint counts per room

These views provide query convenience without compromising normalization.

---

**Conclusion**: The database schema is fully normalized to 3NF, eliminating redundancy while maintaining efficient query performance through proper indexing and strategic use of views.
