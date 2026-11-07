# Complaint Lifecycle State Diagram

## Smart Campus Resource & Complaint Management System

---

## State Diagram (Mermaid)

```mermaid
stateDiagram-v2
    [*] --> registered: Complaint Created
    
    registered --> assigned: Admin/Authority Assigns Staff
    
    assigned --> in_progress: Staff Starts Work
    assigned --> assigned: Reassignment
    
    in_progress --> resolved: Staff Marks Complete
    in_progress --> assigned: Reassignment Mid-Work
    
    resolved --> closed: Reporter Accepts (accept=true)
    resolved --> reopened: Reporter Rejects (accept=false)
    
    reopened --> assigned: Admin/Authority Reassigns
    
    closed --> [*]: Final State
    
    note right of registered
        Initial state
        Trigger creates status_history
        Asset marked as 'faulty'
    end note
    
    note right of assigned
        Stored procedure validates:
        - Staff is maintenance_staff
        - Staff is active
        Previous assignments deactivated
    end note
    
    note right of in_progress
        Staff updates with remarks
        Can upload progress photos
    end note
    
    note right of resolved
        Staff uploads completion photo
        Awaits reporter feedback
    end note
    
    note right of reopened
        Feedback accept=false
        Issue not satisfactory
        Re-enters workflow
    end note
    
    note right of closed
        Feedback accept=true
        Asset status restored if
        no other open complaints
    end note
```

---

## State Descriptions

### 1. **registered** (Initial State)
- **Entry**: Complaint created by student/faculty via mobile app
- **Characteristics**:
  - Reporter selected room, optional asset, category, priority
  - Optional photo attached
  - Status history entry created automatically (trigger)
  - If asset specified, asset marked as 'faulty' (trigger)
- **Exit Conditions**: Admin or authority assigns maintenance staff
- **Validation**: Asset must belong to the specified room (trigger)

### 2. **assigned**
- **Entry**: Admin/authority calls `assign_complaint` procedure
- **Characteristics**:
  - Staff must be active maintenance_staff (procedure validates)
  - Previous assignments marked inactive (`is_active = FALSE`)
  - New assignment record created with remarks
  - Staff notified via push notification
- **Exit Conditions**:
  - Staff starts work → `in_progress`
  - Admin/authority reassigns → `assigned` (same state, new assignment)
- **Special**: Can transition to itself (reassignment)

### 3. **in_progress**
- **Entry**: Assigned staff begins work
- **Characteristics**:
  - Staff updates status with remarks
  - Staff can upload progress photos
  - Time tracking for resolution metrics
- **Exit Conditions**: Staff marks issue as resolved, or admin/authority reassigns to other staff → `assigned`
- **Validation**: Only assigned staff can move to this state

### 4. **resolved**
- **Entry**: Staff marks complaint as complete
- **Characteristics**:
  - Staff uploads completion photo (mandatory in practice)
  - Remarks describe work done
  - Awaits reporter feedback
  - Resolution time recorded
- **Exit Conditions**:
  - Reporter accepts (`accept = true`, typically rating ≥ 4) → `closed`
  - Reporter rejects (`accept = false`, typically rating < 4) → `reopened`
- **Note**: Can remain in this state if reporter doesn't give feedback

### 5. **reopened**
- **Entry**: Reporter rejects resolution (`accept = false`)
- **Characteristics**:
  - Feedback stored with rating and comments
  - Comment explains dissatisfaction
  - Re-enters assignment workflow
  - Tracked separately in analytics
- **Exit Conditions**: Admin/authority reassigns to staff
- **Impact**: Counts as negative performance metric for staff

### 6. **closed** (Final State)
- **Entry**: Reporter accepts resolution (`accept = true`)
- **Characteristics**:
  - Feedback stored with rating and comments
  - `closed_at` timestamp recorded
  - Asset status restored to 'working' if no other open complaints (trigger)
  - Resolution time finalized for analytics
- **Exit Conditions**: None (terminal state)
- **Note**: In practice, closed complaints should not transition further

---

## State Transition Rules (Enforced by Trigger)

### Valid Transitions Matrix

| From State | To State(s) | Condition |
|-----------|-------------|-----------|
| **registered** | assigned | Admin/authority assigns staff |
| **assigned** | in_progress | Staff starts work |
| **assigned** | assigned | Reassignment (new staff) |
| **in_progress** | resolved | Staff completes work |
| **in_progress** | assigned | Reassignment mid-work (admin/authority) |
| **resolved** | closed | Feedback: accept (`accept = true`) |
| **resolved** | reopened | Feedback: reject (`accept = false`) |
| **reopened** | assigned | Admin/authority reassigns |

### Invalid Transitions (Rejected by Trigger)

The `trg_complaint_before_update` trigger enforces the state machine:

```sql
-- Examples of INVALID transitions that trigger error:
registered → in_progress   -- MUST assign first
registered → resolved      -- Cannot skip assignment + work
assigned → closed          -- Must work + resolve + feedback
in_progress → reopened     -- Only a resolved complaint can be rejected
resolved → registered      -- Cannot restart
closed → *                 -- Cannot exit terminal state
```

**Error Message**: `SQLSTATE 45000: Invalid transition from {old_status} to {new_status}`

---

## Automatic State Changes

### 1. Escalation (No State Change)
- **Trigger**: Complaint exceeds `escalation_policy.max_hours * (c.escalation_level + 1)` for its priority
- **Action**: Increment `escalation_level`, log to `escalation_log`, notify authority
- **State**: Remains in current state (registered/assigned/in_progress)
- **Implementation**: MySQL Event Scheduler runs `evt_escalation_check` every 30 minutes calling `run_escalation_check()`

### 2. Asset Status Sync
- **Trigger**: Complaint state changes
- **Actions**:
  - Complaint created with asset → Set asset `working_status = 'faulty'`
  - Complaint closed → Set asset `working_status = 'working'` IF no other open complaints
- **Implementation**: Triggers `trg_complaint_mark_asset_faulty` and `trg_complaint_restore_asset`

---

## Role-Based State Transitions

### Who Can Transition Each State?

| Transition | Allowed Roles | Implementation |
|-----------|---------------|----------------|
| registered → assigned | admin, authority | `assign_complaint` procedure |
| assigned → in_progress | assigned maintenance_staff, authority, admin | `update_complaint_status` |
| in_progress → resolved | assigned maintenance_staff, authority, admin | `update_complaint_status` |
| assigned/in_progress → assigned | admin, authority | `assign_complaint` (reassignment) |
| resolved → closed | reporter (student/faculty) | `close_complaint` procedure |
| resolved → reopened | reporter (student/faculty) | `close_complaint` procedure |
| reopened → assigned | admin, authority | `assign_complaint` procedure |

**Access Control**: Enforced in the API. `PATCH /status` accepts only in_progress and resolved; assigning goes through `/assign` and closing or reopening only through the reporter's `/feedback`.

---

## State Duration Metrics

### Average Time in Each State (from seed data)

These apply to the seeded resolved and closed complaints. Open complaints are seeded 1 to 6 hours old with status changes minutes apart, so the escalation event does not fire on them. The exceptions are #62, #63 and #64, which are 72 hours old on purpose.

| State | Typical Duration | Measured In |
|-------|------------------|-------------|
| **registered** | 1-6 hours | Time until assigned |
| **assigned** | 6-48 hours | Time until work starts |
| **in_progress** | 4-48 hours | Time until resolved |
| **resolved** | 1-24 hours | Time until feedback |
| **reopened** | 1-6 hours | Time until reassigned |
| **closed** | ∞ | Terminal state |

**Total Resolution Time**: `created_at` to `closed_at` (tracked in `complaint` table)

---

## Escalation Overlay

Escalation levels are orthogonal to complaint state:

```
Escalation Level 0: Normal (no escalation)
Escalation Level 1: First escalation (exceeds max_hours * 1: high=48h, medium=96h, low=168h)
Escalation Level 2: Second escalation (exceeds max_hours * 2: high=96h, medium=192h, low=336h)
Escalation Level 3+: Further tier escalation (exceeds max_hours * (level + 1))
```

**Query**: Escalated complaints can be in any state (registered, assigned, in_progress)

---

## Status History Tracking

Every state transition is logged in `status_history`:

```sql
CREATE TABLE status_history (
    history_id INT AUTO_INCREMENT PRIMARY KEY,
    complaint_id INT NOT NULL,
    old_status VARCHAR(20) NULL,      -- NULL for initial creation
    new_status VARCHAR(20) NOT NULL,
    changed_by INT NOT NULL,          -- User who triggered change
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    remarks TEXT NULL
);
```

**Automatic Logging**: `trg_complaint_after_update` creates history entries. The stored procedures publish the acting user and remarks in session variables (`@actor_user_id`, `@status_remarks`), which the trigger reads, so each row names the real actor and is never edited afterwards.

---

## Example Lifecycles

### Happy Path (Accepted First Time)
```
1. registered        (Reporter creates)        t=0h
2. assigned          (Admin assigns)            t=2h
3. in_progress       (Staff starts)             t=8h
4. resolved          (Staff completes)          t=32h
5. closed            (Reporter accepts, ⭐⭐⭐⭐⭐) t=36h
Total: 36 hours
```

### Rejection Path (Work Unsatisfactory)
```
1. registered        (Reporter creates)        t=0h
2. assigned          (Admin assigns)            t=3h
3. in_progress       (Staff starts)             t=10h
4. resolved          (Staff completes)          t=30h
5. reopened          (Reporter rejects, ⭐⭐)    t=32h
6. assigned          (Admin reassigns)          t=34h
7. in_progress       (New staff starts)         t=40h
8. resolved          (Fixed properly)           t=56h
9. closed            (Reporter accepts, ⭐⭐⭐⭐)   t=58h
Total: 58 hours
```

### Escalated Path (Staff Delayed)
```
1. registered        (Reporter creates, priority=high) t=0h
2. assigned          (Admin assigns)                    t=1h
3. in_progress       (Staff starts)                     t=6h
4. [ESCALATED to level 1]                              t=48h (exceeds max_hours*(0+1) = 48h for high)
5. resolved          (Staff finally completes)          t=52h
6. closed            (Reporter accepts)                 t=54h
Total: 54 hours, escalation level: 1
```

---

## State Persistence

### Database Representation

**Current State**: `complaint.status` (ENUM)
- Source of truth for current state
- Indexed for fast queries
- Updated via stored procedures or validated UPDATE

**Historical States**: `status_history` table
- Complete audit trail
- Who changed it, when, and why (remarks)
- Used for analytics and dispute resolution

**State Metadata**:
- `complaint.created_at` - Entry into system
- `complaint.updated_at` - Last state change
- `complaint.closed_at` - Entry into terminal state
- `assignment.assigned_at` - Entry into assigned state
- `feedback.given_at` - Transition to closed/reopened

---

## Analytics Queries on States

### 1. Complaint Distribution by State
```sql
SELECT status, COUNT(*) as count
FROM complaint
GROUP BY status;
```

### 2. Average Time Per State
```sql
SELECT 
    new_status,
    AVG(TIMESTAMPDIFF(HOUR, LAG(changed_at) OVER (PARTITION BY complaint_id ORDER BY changed_at), changed_at)) as avg_hours
FROM status_history
GROUP BY new_status;
```

### 3. Reopened Complaints (Quality Issues)
```sql
SELECT c.complaint_id, c.description, f.rating, f.comment
FROM complaint c
JOIN feedback f ON c.complaint_id = f.complaint_id
WHERE c.status = 'reopened' OR (c.status = 'closed' AND f.rating < 4);
```

---

## State Machine Implementation

### Database Level (MySQL)
- **Trigger**: `trg_complaint_before_update` validates transitions
- **Procedures**: `assign_complaint`, `update_complaint_status`, `close_complaint` enforce rules
- **Events**: `evt_escalation_check` for automatic escalation

### API Level (FastAPI)
- **Endpoints**: Specific routes per transition
- **Validation**: Pydantic schemas ensure valid input
- **Authorization**: Role checks prevent unauthorized transitions

### Mobile Level (Flutter)
- **UI**: State-specific screens and actions
- **Constraints**: Buttons enabled/disabled based on role and state
- **Feedback**: Visual indicators (colors, icons) per state

---

## Conclusion

The complaint lifecycle is a carefully designed state machine that:
- ✅ Enforces business rules at database level (triggers)
- ✅ Provides role-based access control
- ✅ Tracks complete audit trail (status_history)
- ✅ Supports automatic escalation without state changes
- ✅ Handles rejection and rework (reopened state)
- ✅ Integrates with asset management (status sync)
- ✅ Generates metrics for performance analysis

**Key Insight**: State transitions are not just status updates—they trigger business logic (notifications, asset status changes, history logging) that maintains system consistency.
