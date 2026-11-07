# Entity-Relationship (ER) Diagram

## Smart Campus Resource & Complaint Management System

### Exporting This Diagram to an Image

`docs/er_diagram.png` is not in the repository: no Mermaid renderer is installed on the development machine. The diagram below was compared with the live database on November 7, 2026, and it matches all 16 tables, their columns and all 22 foreign keys. To create the image, use either option:

**Option 1, in the browser (no install):** open https://mermaid.live, paste the code block below (without the ```` ```mermaid ```` fence lines), then use **Actions > PNG** or **SVG**. Save the file as `docs/er_diagram.png`.

**Option 2, from the command line (needs Node.js, which is installed).** Save the code block as `er.mmd`, then run this from the `docs` folder. It downloads the Mermaid CLI and uses your installed Chrome:

```powershell
Set-Content -Path puppeteer.json -Value '{"executablePath":"C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe"}'
$env:PUPPETEER_SKIP_DOWNLOAD = "1"
npx.cmd -y @mermaid-js/mermaid-cli -i er.mmd -o er_diagram.png -p puppeteer.json -s 3 -b white
```

Some Markdown viewers, including GitHub and the VS Code Mermaid extension, also show the diagram directly.

### ER Diagram (Mermaid Syntax)

```mermaid
erDiagram
    BUILDING ||--o{ FLOOR : contains
    USERS |o--o{ BUILDING : "escalation_authority"
    FLOOR ||--o{ ROOM : contains
    ROOM ||--o{ ASSET : contains
    USERS |o--o{ ROOM : "incharge_of"
    
    ROLE ||--o{ USERS : has
    USERS ||--o{ COMPLAINT : reports
    USERS ||--o{ ASSIGNMENT : "assigned_to"
    USERS ||--o{ ASSIGNMENT : "assigned_by"
    USERS ||--o{ STATUS_HISTORY : changes
    USERS ||--o| FACULTY : "is_a"
    USERS ||--o{ DEVICE_TOKEN : owns
    USERS ||--o{ AUDIT_LOG : generates
    
    ROOM |o--o{ FACULTY : "seats"
    
    ROOM ||--o{ COMPLAINT : "located_in"
    ASSET |o--o{ COMPLAINT : "relates_to"
    COMPLAINT_CATEGORY ||--o{ COMPLAINT : categorizes
    
    COMPLAINT ||--o{ ASSIGNMENT : "has"
    COMPLAINT ||--o{ STATUS_HISTORY : tracks
    COMPLAINT ||--o| FEEDBACK : receives
    COMPLAINT ||--o{ ESCALATION_LOG : escalates
    
    USERS ||--o{ ESCALATION_LOG : "escalated_to"
    
    BUILDING {
        int building_id PK
        string name UK
        int total_floors
        boolean has_lift
        int authority_id FK
        datetime created_at
    }
    
    FLOOR {
        int floor_id PK
        int building_id FK
        int floor_no
        datetime created_at
    }
    
    ROOM {
        int room_id PK
        int floor_id FK
        string room_no
        string name
        enum type
        int capacity
        int incharge_id FK
        datetime created_at
    }
    
    ASSET {
        int asset_id PK
        int room_id FK
        string name
        enum category
        date installation_date
        enum working_status
        datetime created_at
    }
    
    ROLE {
        int role_id PK
        string role_name UK
    }
    
    USERS {
        int user_id PK
        string name
        string email UK
        string identifier UK
        string password_hash
        int role_id FK
        enum status
        datetime created_at
    }
    
    FACULTY {
        int user_id PK_FK
        string designation
        int staffroom_id FK
    }
    
    DEVICE_TOKEN {
        int token_id PK
        int user_id FK
        string token
        enum platform
        datetime updated_at
    }
    
    COMPLAINT_CATEGORY {
        int category_id PK
        string name UK
    }
    
    COMPLAINT {
        int complaint_id PK
        int reporter_id FK
        int room_id FK
        int asset_id FK
        int category_id FK
        text description
        enum priority
        enum status
        int escalation_level
        datetime created_at
        datetime updated_at
        datetime closed_at
    }
    
    ASSIGNMENT {
        int assignment_id PK
        int complaint_id FK
        int staff_id FK
        int assigned_by FK
        datetime assigned_at
        text remarks
        boolean is_active
    }
    
    STATUS_HISTORY {
        int history_id PK
        int complaint_id FK
        string old_status
        string new_status
        int changed_by FK
        datetime changed_at
        text remarks
    }
    
    FEEDBACK {
        int feedback_id PK
        int complaint_id FK_UK
        int rating
        text comment
        datetime given_at
    }
    
    ESCALATION_POLICY {
        enum priority PK
        int max_hours
    }
    
    ESCALATION_LOG {
        int escalation_id PK
        int complaint_id FK
        int level
        datetime escalated_at
        int escalated_to FK
    }
    
    AUDIT_LOG {
        int audit_id PK
        int user_id FK
        string action
        string entity
        int entity_id
        datetime at
    }
```

## Entity Descriptions

### Core Entities

#### BUILDING
Campus buildings containing floors and rooms.
- **Attributes**: building_id (PK), name (unique), total_floors, has_lift, authority_id (FK to users, nullable), created_at
- **Relationships**: Contains multiple floors; optionally names the authority who receives its escalations

#### FLOOR
Individual floors within buildings.
- **Attributes**: floor_id (PK), building_id (FK), floor_no, created_at
- **Relationships**: Belongs to one building, contains multiple rooms
- **Constraint**: UNIQUE(building_id, floor_no)

#### ROOM
Physical rooms (labs, classrooms, staff rooms, washrooms, lifts, staircases).
- **Attributes**: room_id (PK), floor_id (FK), room_no, name, type, capacity, incharge_id (FK to users), created_at
- **Relationships**: Located on one floor, contains multiple assets, optionally has one faculty in-charge
- **Constraint**: UNIQUE(floor_id, room_no)

#### ASSET
Equipment and fixtures within rooms.
- **Attributes**: asset_id (PK), room_id (FK), name, category, installation_date, working_status, created_at
- **Relationships**: Located in one room, can have multiple complaints
- **Categories**: electrical, network, furniture, equipment, plumbing

### User & Role Entities

#### ROLE
Fixed user roles in the system.
- **Attributes**: role_id (PK), role_name (unique)
- **Values**: student, faculty, maintenance_staff, authority, admin

#### USERS
System users with authentication credentials.
- **Attributes**: user_id (PK), name, email (unique), identifier (unique USN/Employee ID), password_hash, role_id (FK), status, created_at
- **Relationships**: Has one role, can report complaints, be assigned complaints, change statuses

#### FACULTY
Specialization of users for faculty members.
- **Attributes**: user_id (PK, FK to users), designation, staffroom_id (FK to room)
- **Relationships**: Is-a relationship with users, optionally seated in one staff room
- **Note**: Separate table maintains 1NF (faculty-specific attributes)

#### DEVICE_TOKEN
FCM tokens for push notifications (multi-device support).
- **Attributes**: token_id (PK), user_id (FK), token, platform, updated_at
- **Relationships**: Belongs to one user
- **Note**: Separate table maintains 1NF (one user can have multiple devices)

### Complaint Management Entities

#### COMPLAINT_CATEGORY
Fixed complaint categories.
- **Attributes**: category_id (PK), name (unique)
- **Values**: electrical, network, furniture, cleaning, plumbing, equipment

#### COMPLAINT
Core entity tracking facility issues.
- **Attributes**: complaint_id (PK), reporter_id (FK), room_id (FK), asset_id (FK, nullable), category_id (FK), description, priority, status, escalation_level, timestamps
- **Relationships**: Reported by one user, located in one room, optionally relates to one asset, has one category
- **Lifecycle States**: registered → assigned → in_progress → resolved → closed/reopened

#### ASSIGNMENT
Tracks complaint assignments to maintenance staff (supports reassignment history).
- **Attributes**: assignment_id (PK), complaint_id (FK), staff_id (FK), assigned_by (FK), assigned_at, remarks, is_active
- **Relationships**: One complaint assigned to one staff member at a time
- **Note**: is_active flag tracks current assignment; history preserved

#### STATUS_HISTORY
Audit trail of complaint status changes.
- **Attributes**: history_id (PK), complaint_id (FK), old_status, new_status, changed_by (FK), changed_at, remarks
- **Relationships**: Tracks one complaint's status changes, performed by users

#### FEEDBACK
Reporter's feedback on resolved complaints.
- **Attributes**: feedback_id (PK), complaint_id (FK, unique), rating (1-5), comment, given_at
- **Relationships**: One-to-one with complaint
- **Note**: Separate table maintains 3NF (feedback is optional and comes after resolution)

#### ESCALATION_POLICY
Configurable time limits for complaint escalation by priority.
- **Attributes**: priority (PK), max_hours
- **Relationships**: Lookup table joined on `complaint.priority = escalation_policy.priority` (not a declared foreign key)

#### ESCALATION_LOG
History of complaint escalations to authority.
- **Attributes**: escalation_id (PK), complaint_id (FK), level, escalated_at, escalated_to (FK)
- **Relationships**: One complaint can be escalated multiple times (levels)

#### AUDIT_LOG
System-wide audit trail.
- **Attributes**: audit_id (PK), user_id (FK), action, entity, entity_id, at
- **Relationships**: Tracks all significant user actions

## Key Relationships

### One-to-Many
- BUILDING → FLOOR
- FLOOR → ROOM
- ROOM → ASSET
- USERS → COMPLAINT (reporter)
- USERS → ASSIGNMENT (assignee)
- COMPLAINT → ASSIGNMENT
- COMPLAINT → STATUS_HISTORY
- COMPLAINT → ESCALATION_LOG

### One-to-One
- USERS ← FACULTY (specialization)
- COMPLAINT ← FEEDBACK

### Many-to-One
- USERS → ROLE
- COMPLAINT → COMPLAINT_CATEGORY
- COMPLAINT → ROOM
- COMPLAINT → ASSET (optional)
- ROOM → USERS (incharge, optional)
- FACULTY → ROOM (staffroom, optional)

## Cardinality Notation

- `||--o{` : One-to-many (mandatory to optional many)
- `}o--||` : Many-to-one (optional many to mandatory one)
- `||--o|` : One-to-zero-or-one (a user may be faculty; a complaint may have feedback)
- `|o--o{` : Optional one to many (a room may have an in-charge)

## Business Rules Enforced

1. **Complaint Lifecycle**: Status transitions validated by trigger (registered → assigned → in_progress → resolved → closed/reopened)
2. **Asset-Room Consistency**: Asset must belong to the specified room (trigger validation)
3. **Assignment Validity**: Only active maintenance_staff can be assigned (procedure validation)
4. **Feedback Timing**: Feedback only allowed on resolved complaints
5. **Escalation**: Automatic escalation based on priority and age via MySQL Event Scheduler (`evt_escalation_check` runs every 30 minutes, calling `run_escalation_check()`; condition: `TIMESTAMPDIFF(HOUR, created_at, NOW()) > ep.max_hours * (c.escalation_level + 1)`)
6. **Asset Status Sync**: Asset marked faulty on complaint creation, restored when all complaints closed
7. **Single Active Assignment**: `assign_complaint` deactivates earlier rows, so one assignment per complaint has is_active = TRUE (enforced by the procedure, not by a constraint)

## Constraints Summary

### Primary Keys (PK)
All entities have surrogate integer primary keys for efficiency.

### Foreign Keys (FK)
All relationships enforced with foreign key constraints.

### Unique Constraints (UK)
- building.name
- role.role_name
- users.email, users.identifier
- complaint_category.name
- (building_id, floor_no) in floor
- (floor_id, room_no) in room
- complaint_id in feedback
- (user_id, token) in device_token

### Check Constraints
- building.total_floors > 0
- floor.floor_no >= 0
- room.capacity > 0 (if not null)
- feedback.rating BETWEEN 1 AND 5
- escalation_policy.max_hours > 0

### ON DELETE Rules
- CASCADE: floor → room, room → asset, complaint → assignment/history/feedback
- SET NULL: room.incharge_id, faculty.staffroom_id, complaint.asset_id, building.authority_id
- RESTRICT: role → users, room/asset → complaint (prevents deletion of referenced data)

---

This ER model supports a complete complaint management lifecycle with full audit trail, automatic escalation, role-based access, and extensibility for future requirements.
