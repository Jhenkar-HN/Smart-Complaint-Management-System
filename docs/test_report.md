# Comprehensive Test & Verification Report

**Smart Campus Resource & Complaint Management System**  
**Date**: November 6, 2026  
**Environment**: Windows 11, PowerShell, Python 3.13.14, MySQL Server 8.4, MongoDB Community 9.0.4, Flutter 3.38.6 (Dart 3.10.4)  

---

## 1. Executive Summary

This report documents the end-to-end verification, security hardening, and testing performed across the entire system. All components were evaluated against production requirements:
- **Relational Integrity & Procedures (MySQL 8.4)**: 16 base tables in 3NF schema, 7 analytical views, 6 triggers, 4 stored procedures, 1 automated event scheduler (`EVERY 30 MINUTE`), and a least-privilege security model (`app_user` restricted to `localhost` with immutable audit tables).
- **Document & Metadata Store (MongoDB 9.0.4)**: 4 collections (`activity_logs`, `attachment_metadata`, `notification_log`, `nlp_results`) with non-fatal operational fallback.
- **FastAPI Backend (0.0.0.0:8000)**: 7 routers (`admin`, `analytics`, `auth`, `campus`, `complaints`, `nlp`, `notifications`), JWT authentication, RBAC authorization, SQL injection defense, file validation, and RESTful lifecycle management.
- **NLP & Entity Extraction Engine**: TF-IDF + Logistic Regression category classifier, rule-based priority engine, and rapidfuzz room/asset entity matcher with database grounding.
- **Flutter Mobile Client**: Material 3 interface across 8 primary screens, comprehensive widget tests, and role-adaptive dashboards.

**Test & Verification Summary**:
- **Pytest Suite**: **32 passed**, 0 failed (8.19s execution time)
- **Live E2E Integration Suite (`tests/e2e_live.py`)**: **Passed 100%** against real running API (all 5 roles authenticated, 11 RBAC 403 constraints verified, student horizontal isolation verified, 9-step complaint lifecycle with rejection/reopening verified, SLA escalation to Level 1 verified, MongoDB notification delivery verified).
- **Flutter Test Suite**: **12 passed**, 0 failed (screens_test.dart)
- **Flutter Analyzer**: **0 issues found** (`flutter analyze` clean)
- **NLP Evaluation Results**:
  - Held-out test split (80/20 on 415 rows): **83.13%** (69/83)
  - Development Benchmark (`tests/nlp_samples.csv` - 30 samples, used during development):
    - Category Classification: **96.7%** (29/30)
    - Priority Detection: **96.7%** (29/30)
    - Room Entity Matching: **100.0%** (30/30)
    - Asset Entity Matching: **86.7%** (26/30)
  - Unbiased Fresh Hold-Out (`tests/nlp_holdout.csv` - 30 unseen samples, zero tuning):
    - Category Classification: **93.3%** (28/30)
    - Priority Detection: **63.3%** (19/30)
    - Room Entity Matching: **100.0%** (30/30)
    - Asset Entity Matching: **93.3%** (28/30)

---

## 2. Complete Pytest Suite Output

Executed using: `& "backend\venv\Scripts\python.exe" -m pytest -v`

```text
============================= test session starts =============================
platform win32 -- Python 3.13.14, pytest-9.2.0, pluggy-1.7.0 -- C:\5th SEM\DBMS\PROJECT\backend\venv\Scripts\python.exe
cachedir: .pytest_cache
rootdir: C:\5th SEM\DBMS\PROJECT
plugins: anyio-4.16.0, asyncio-1.4.1.post1
asyncio: mode=Mode.STRICT, debug=False, asyncio_default_fixture_loop_scope=None, asyncio_default_test_loop_scope=function
collecting ... collected 32 items

tests/test_api.py::test_root_and_health PASSED                           [  3%]
tests/test_api.py::test_auth_logins_all_roles PASSED                     [  6%]
tests/test_api.py::test_auth_login_invalid_credentials PASSED            [  9%]
tests/test_api.py::test_campus_endpoints PASSED                          [ 12%]
tests/test_api.py::test_complaint_lifecycle_workflow PASSED              [ 15%]
tests/test_api.py::test_analytics_endpoints PASSED                       [ 18%]
tests/test_api.py::test_nlp_suggest_endpoint PASSED                      [ 21%]
tests/test_api.py::test_rbac_forbidden_endpoints_and_student_isolation PASSED [ 25%]
tests/test_api.py::test_sql_injection_defense PASSED                     [ 28%]
tests/test_api.py::test_upload_validation_wrong_type_and_oversize PASSED [ 31%]
tests/test_api.py::test_notifications_endpoints_and_patch_mark_read PASSED [ 34%]
tests/test_api.py::test_mongo_failure_is_non_fatal PASSED                [ 37%]
tests/test_api.py::test_admin_management_crud_and_rbac PASSED            [ 40%]
tests/test_api.py::test_complaints_priority_update_and_filters PASSED    [ 43%]
tests/test_database.py::test_schema_tables_exist PASSED                  [ 46%]
tests/test_database.py::test_trigger_invalid_status_transition PASSED    [ 50%]
tests/test_database.py::test_trigger_asset_room_validation PASSED        [ 53%]
tests/test_database.py::test_procedure_assign_complaint_invalid_role PASSED [ 56%]
tests/test_database.py::test_procedure_assign_and_lifecycle PASSED       [ 59%]
tests/test_database.py::test_views_return_data PASSED                    [ 62%]
tests/test_database.py::test_assign_complaint_rollback_leaves_state_unchanged PASSED [ 65%]
tests/test_database.py::test_closed_at_set_on_close_and_status_history_written_by_trigger PASSED [ 68%]
tests/test_database.py::test_escalation_via_run_escalation_check PASSED  [ 71%]
tests/test_database.py::test_app_user_cannot_update_or_delete_status_history PASSED [ 75%]
tests/test_nlp.py::test_model_files_exist PASSED                         [ 78%]
tests/test_nlp.py::test_predict_category_electrical PASSED               [ 81%]
tests/test_nlp.py::test_predict_category_network PASSED                  [ 84%]
tests/test_nlp.py::test_predict_category_plumbing PASSED                 [ 87%]
tests/test_nlp.py::test_detect_priority_levels PASSED                    [ 90%]
tests/test_nlp.py::test_fuzzy_match_room PASSED                          [ 93%]
tests/test_nlp.py::test_fuzzy_match_asset PASSED                         [ 96%]
tests/test_nlp.py::test_suggest_complaint_details PASSED                 [100%]

======================= 32 passed, 57 warnings in 8.19s =======================
```

---

## 3. Test Coverage Breakdown

### A. API & Security Layer (`tests/test_api.py` - 14 Tests)
1. **Health Check (`test_root_and_health`)**: Confirms root redirect and `/health` verifies both MySQL and MongoDB (`mongodb: true`, `mysql: true`).
2. **Role Authentication (`test_auth_logins_all_roles`)**: Verifies JWT generation for all 5 roles (`student`, `faculty`, `maintenance_staff`, `authority`, `admin`).
3. **Invalid Auth Defense (`test_auth_login_invalid_credentials`)**: Verifies rejection of malformed or invalid credentials (HTTP 401).
4. **Campus Hierarchy Endpoints (`test_campus_endpoints`)**: Verifies buildings, floors, and rooms navigation APIs.
5. **Full Lifecycle (`test_complaint_lifecycle_workflow`)**: Executes complete lifecycle: creation -> assignment -> in_progress -> resolved -> feedback -> closed.
6. **Analytics Queries (`test_analytics_endpoints`)**: Verifies summary statistics, department workload, category breakdown, and escalation counts.
7. **NLP Suggestion API (`test_nlp_suggest_endpoint`)**: Tests live `/nlp/suggest` endpoint.
8. **RBAC & Isolation (`test_rbac_forbidden_endpoints_and_student_isolation`)**:
   - Asserts students receive HTTP 403 on staff/authority/admin endpoints (`/complaints/{id}/assign`, `/analytics/run-escalation-check`).
   - Asserts students cannot access complaints filed by other students (data isolation enforced).
9. **SQL Injection Defense (`test_sql_injection_defense`)**:
   - Sends payload `' OR '1'='1' --` on `/auth/login` email and password fields.
   - Injects union/drop payloads (`'; DROP TABLE complaint; --`) in title and description fields. All handled safely via parameterized queries without syntax errors or data loss.
10. **File Upload Validation (`test_upload_validation_wrong_type_and_oversize`)**:
    - Rejects disallowed file types (`application/x-msdownload`, `.exe`) with HTTP 400.
    - Rejects oversized files (> 5MB) with HTTP 400.
11. **Notifications API (`test_notifications_endpoints_and_patch_mark_read`)**:
    - Verifies `GET /notifications` returns current user notifications.
    - Verifies `PATCH /notifications/{id}/read` marks notification as read in MongoDB.
12. **MongoDB Fault Tolerance (`test_mongo_failure_is_non_fatal`)**:
    - Simulates MongoDB disconnection/failure.
    - Confirms that complaint creation, assignment, and status updates succeed in MySQL without throwing 500 errors.
13. **Admin Management CRUD & RBAC (`test_admin_management_crud_and_rbac`)**:
    - Verifies admin creation of rooms and assets, status toggles on users.
    - Asserts non-admin users receive 403 Forbidden on admin modification endpoints.
14. **Priority Overrides & Filtering (`test_complaints_priority_update_and_filters`)**:
    - Tests authority capability to adjust complaint priority.
    - Verifies status, category, and date filtering logic on complaints listing.

### B. Database & Stored Procedures (`tests/test_database.py` - 10 Tests)
1. **Schema Integrity (`test_schema_tables_exist`)**: Verifies existence of all 16 relational base tables in `campus_complaint_db`.
2. **Status Transition Trigger (`test_trigger_invalid_status_transition`)**: Verifies trigger `trg_complaint_before_update` prevents illegal jumps (e.g., `assigned` -> `closed` directly).
3. **Asset Room Validation Trigger (`test_trigger_asset_room_validation`)**: Verifies trigger `trg_complaint_validate_asset` rejects linking an asset to a complaint if the asset is not physically inside the complaint's room.
4. **Procedure Validation (`test_procedure_assign_complaint_invalid_role`)**: Confirms `assign_complaint` procedure raises error when assigning to non-staff user.
5. **Procedure Lifecycle (`test_procedure_assign_and_lifecycle`)**: Verifies atomic status and assignment updates via stored procedure.
6. **Analytics Views (`test_views_return_data`)**: Confirms all 7 analytical views query successfully.
7. **Transaction Rollback Atomicity (`test_assign_complaint_rollback_leaves_state_unchanged`)**:
   - Asserts that if an assignment fails midway, `START TRANSACTION` / `ROLLBACK` leaves complaint status, assignment table, and status history completely untouched.
8. **Close Trigger & Status History (`test_closed_at_set_on_close_and_status_history_written_by_trigger`)**:
   - Confirms that updating status to `closed` automatically sets `closed_at = NOW()` via trigger and writes an audit row into `status_history`.
9. **Escalation Procedure (`test_escalation_via_run_escalation_check`)**:
   - Backdates an overdue complaint past SLA.
   - Calls `CALL run_escalation_check()`.
   - Confirms `escalation_level = 1`, `escalation_log` contains entry, and re-running immediately does NOT cause double escalation.
10. **Least-Privilege Security Defense (`test_app_user_cannot_update_or_delete_status_history`)**:
    - Connects directly using `app_user` credentials.
    - Attempts `UPDATE status_history` and `DELETE FROM status_history`.
    - Confirms MySQL returns error 1142 (`UPDATE/DELETE command denied to user 'app_user'@'localhost'`).

### C. NLP Unit Tests (`tests/test_nlp.py` - 8 Tests)
1. Model files existence (`vectorizer.pkl`, `classifier.pkl`).
2. Category prediction: Electrical.
3. Category prediction: Network.
4. Category prediction: Plumbing.
5. Priority rule detection: High, Medium, Low.
6. Fuzzy room matching: Name, room number, fallback.
7. Fuzzy asset matching: Asset noun matching, noise rejection.
8. End-to-end `suggest_complaint_details` pipeline.

---

## 4. NLP Evaluation Report & Honesty Analysis

Executed using: `& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py`

### A. Dataset Disclosure
- **Training Data**: The training dataset `data/complaints_labelled.csv` contains 415 rows across 6 categories (`cleaning`, `electrical`, `equipment`, `furniture`, `network`, `plumbing`).
- **Generation Method**: The training samples were **synthetically generated using combinatorial template scripts** (`backend/nlp/expand_dataset.py`) combining campus templates, equipment nouns, fault descriptors, and room contexts.
- **Development Benchmark**: `tests/nlp_samples.csv` (30 samples) was constructed and used during development to tune the fuzzy matching weights and keyword heuristics.

### B. Held-Out Test Split (Category Classifier)
- **Split**: 80% Train (332 rows), 20% Held-Out Test (83 rows)
- **Model**: TF-IDF Vectorizer (ngram_range=(1,2), min_df=2) + Logistic Regression (C=1.0, class_weight='balanced')

**Overall Test Accuracy: 83.13% (69 / 83)**

#### Classification Report:
| Category | Precision | Recall | F1-Score | Support |
| :--- | :---: | :---: | :---: | :---: |
| **cleaning** | 0.7143 | 0.7692 | 0.7407 | 13 |
| **electrical** | 0.7143 | 0.7143 | 0.7143 | 14 |
| **equipment** | 0.7857 | 0.7857 | 0.7857 | 14 |
| **furniture** | 0.8750 | 0.9333 | 0.9032 | 15 |
| **network** | 1.0000 | 0.7857 | 0.8800 | 14 |
| **plumbing** | 0.9286 | 1.0000 | 0.9630 | 13 |
| **Macro Average** | **0.8363** | **0.8314** | **0.8312** | **83** |
| **Weighted Average** | **0.8371** | **0.8313** | **0.8315** | **83** |

#### Confusion Matrix:
```text
                  Pred: cleaning  Pred: electrical  Pred: equipment  Pred: furniture  Pred: network  Pred: plumbing
True: cleaning                10                 1                0                1              0               1
True: electrical               3                10                1                0              0               0
True: equipment                0                 2               11                1              0               0
True: furniture                0                 1                0               14              0               0
True: network                  1                 0                2                0             11               0
True: plumbing                 0                 0                0                0              0              13
```

---

### C. Comparison: Development Benchmark vs. Fresh Unbiased Hold-Out

To prevent overfitting illusions, a fresh set of 30 authentic student complaints (`tests/nlp_holdout.csv`) was created with diverse colloquial phrasing, indirect complaints, Indian English idioms, and informal structures. **Neither `predict.py` nor the training dataset was modified or tuned against this file.**

| Evaluation Metric | Development Benchmark (`nlp_samples.csv`) | Fresh Unbiased Hold-Out (`nlp_holdout.csv`) | Delta / Finding |
| :--- | :---: | :---: | :---: |
| **Category Classification** | **96.7%** (29/30) | **93.3%** (28/30) | **-3.4%**: Category classifier generalizes strongly to unseen phrasing. |
| **Priority Detection** | **96.7%** (29/30) | **63.3%** (19/30) | **-33.4%**: Rule-based priority heuristic struggles with indirect urgency words (e.g., "tripping repeatedly", "castor wheels", "sewer odor"). |
| **Room Entity Matching** | **100.0%** (30/30) | **100.0%** (30/30) | **0.0%**: Word-boundary regex + token length matching achieves robust room grounding. |
| **Asset Entity Matching** | **86.7%** (26/30) | **93.3%** (28/30) | **+6.6%**: Strict noun-filtering reliably avoids false-positive asset associations. |

#### Analysis of Hold-Out Discrepancies:
1. **Priority Rule Brittleness**: The priority engine uses regex keyword matching for high-urgency cues (`sparks`, `fire`, `burst`, `flood`, `emergency`, `shock`). When complaints use natural descriptions of serious hazards without explicit trigger keywords (e.g., *"The main circuit breaker keeps tripping repeatedly"* or *"Heavy sewer odor escaping from floor drain"*), the heuristic defaults to `medium` or `low`.
2. **Category Ambiguity**: One electrical failure (*"Massive burning smell and sparks noticed behind the server rack"*) was misclassified as `network` due to the strong co-occurrence of "server rack" with networking equipment.

---

## 5. Live End-to-End Suite Output (`tests/e2e_live.py`)

Executed against the live running API server at `http://localhost:8000` with active MySQL and MongoDB backends:

```text
======================================================================
 SMART CAMPUS SYSTEM: LIVE END-TO-END VERIFICATION
 Target API: http://localhost:8000
======================================================================
Health check: {'status': 'healthy', 'mysql': True, 'mongodb': True}
[*] Authenticating all roles at http://localhost:8000...
    [OK] Logged in as ADMIN      (admin@rvce.edu.in)
    [OK] Logged in as AUTHORITY  (hod.cse@rvce.edu.in)
    [OK] Logged in as STAFF      (ramesh.m@rvce.edu.in)
    [OK] Logged in as STAFF2     (suresh.m@rvce.edu.in)
    [OK] Logged in as FACULTY    (priya.sharma@rvce.edu.in)
    [OK] Logged in as STUDENT    (rahul.k@rvce.edu.in)
    [OK] Logged in as STUDENT2   (sneha.a@rvce.edu.in)

======================================================================
 1. ROLE-BASED ACCESS CONTROL & 403 FORBIDDEN ENFORCEMENT
======================================================================
    [OK] Student forbidden from POST /admin/rooms -> 403
    [OK] Student forbidden from GET /analytics/stats -> 403
    [OK] Student forbidden from POST /complaints/{id}/assign -> 403
    [OK] Faculty forbidden from POST /admin/rooms -> 403
    [OK] Faculty forbidden from GET /analytics/stats -> 403
    [OK] Staff forbidden from GET /analytics/stats -> 403
    [OK] Staff forbidden from POST /complaints/{id}/assign -> 403
    [OK] Staff forbidden from POST /admin/rooms -> 403
    [OK] Authority forbidden from POST /admin/rooms -> 403
    [OK] Authority forbidden from PATCH /admin/users/{id}/status -> 403
    [OK] Student horizontal isolation verified: student2 cannot view student1 complaint -> 403
[+] All RBAC 403 forbidden constraints verified successfully.

======================================================================
 2. FULL COMPLAINT LIFECYCLE & REOPEN WORKFLOW
======================================================================

[*] Step 1: Student creates new complaint...
    [OK] Complaint #341 created with status 'registered'

[*] Step 2: Authority assigns complaint to Staff 1 (Ramesh)...
    [OK] Complaint #341 assigned to staff_id=45, status='assigned'

[*] Step 3: Staff 1 moves complaint to in_progress...
    [OK] Complaint #341 updated to status='in_progress'

[*] Step 4: Staff 1 uploads completion photo and marks resolved...
    [OK] Completion photo uploaded successfully
    [OK] Complaint #341 updated to status='resolved'

[*] Step 5: Student rejects resolution via feedback (rating=2, accept=False)...
    [OK] Complaint #341 rejected and status is now 'reopened'

[*] Step 6: Admin reassigns reopened complaint to Staff 2 (Suresh)...
    [OK] Complaint #341 reassigned to staff_id=46, status='assigned'

[*] Step 7: Staff 2 moves complaint to in_progress...
    [OK] Complaint #341 updated to status='in_progress'

[*] Step 8: Staff 2 marks complaint resolved...
    [OK] Complaint #341 updated to status='resolved'

[*] Step 9: Student accepts resolution with 5 stars (accept=True)...
    [OK] Complaint #341 closed successfully at 2026-11-06T20:38:27

[*] Step 10: Verifying status history audit trail...
    [OK] Status history recorded 9 transitions in MySQL:
        None         -> registered   (by user 54): Complaint created
        registered   -> assigned     (by user 54): Status updated
        assigned     -> in_progress  (by user 45): Arrived at Classroom 101 with tools
        in_progress  -> resolved     (by user 45): Replaced faulty switch capacitor
        resolved     -> reopened     (by user 54): Status updated
        reopened     -> assigned     (by user 54): Status updated
        assigned     -> in_progress  (by user 46): Complete wiring harness overhaul
        in_progress  -> resolved     (by user 46): Entire regulator box and wiring replaced. Tested at all 5 speeds.
        resolved     -> closed       (by user 54): Status updated

======================================================================
 3. AUTOMATIC ESCALATION & NOTIFICATIONS
======================================================================

[*] Creating high-priority complaint for escalation test...
    [OK] Created complaint #342 (initial escalation_level=0)
    [OK] Backdated complaint #342 created_at by 72 hours

[*] Triggering run-escalation-check via POST /analytics/run-escalation-check...
    [OK] Stored procedure run_escalation_check() completed via API
    [OK] Verified in MySQL: complaint #342 escalated to level 1
    [OK] Authority verified complaint #342 appears in /analytics/escalations

[*] Verifying notification delivery in GET /notifications...
    [OK] Staff fetched 14 notification(s) from MongoDB
    [OK] Sample notification: title='Complaint Assigned', id='6aeded6a33f60fb1f338470b', read=False
    [OK] PATCH /notifications/6aeded6a33f60fb1f338470b/read successfully set read=True

======================================================================
 [+] ALL LIVE END-TO-END VERIFICATION CHECKS PASSED SUCCESSFULLY
======================================================================
```

---

## 6. Mobile Application Verification (Flutter)

### A. Static Code Analysis (`flutter analyze`)
Executed in `mobile/`:
```text
Analyzing mobile...                                             
No issues found! (ran in 19.7s)
```

### B. Widget & Screen Test Suite (`flutter test`)
Executed in `mobile/`:
```text
00:00 +0: loading C:/5th SEM/DBMS/PROJECT/mobile/test/screens_test.dart
00:00 +0: LoginScreen Widget Tests renders portal title, quick demo role chips, and inputs
00:00 +1: LoginScreen Widget Tests renders portal title, quick demo role chips, and inputs
00:00 +2: HomeScreen Widget Tests renders filter chips and FloatingActionButton for student
00:01 +3: CreateComplaintScreen Widget Tests renders complaint submission form fields and NLP action
00:01 +4: ComplaintDetailScreen Widget Tests renders detail sections with audit trail and role-gated buttons
00:01 +5: AnalyticsDashboardScreen Widget Tests renders analytics layout with KPI cards and views
00:02 +6: RegisterScreen Widget Tests renders registration form fields and student/faculty role toggle
00:02 +7: NotificationsScreen Widget Tests renders notifications list with items and read state
00:02 +8: AdminManagementScreen Widget Tests renders 3 admin tabs and displays users, rooms, assets
00:03 +9: HomeScreen Scope Tabs & Actions Widget Tests renders My Lab/Room tab for faculty
00:03 +10: HomeScreen Scope Tabs & Actions Widget Tests renders Escalated tab and Admin Management icon for admin
00:03 +11: ComplaintDetailScreen Priority & Assign Widget Tests renders Priority button and opens dialog for authority
00:04 +12: All tests passed!
```
- **Total Flutter Tests**: 12 passed, 0 failed.

---

## 7. Security & Database Hardening Summary

| Check / Requirement | Target Specification | Verified State |
| :--- | :--- | :--- |
| **MySQL User Privileges** | `app_user` host restriction | Restricted strictly to `localhost` (`'app_user'@'localhost'`). Remote access disabled. |
| **Audit Table Immutability** | No UPDATE / DELETE on audit logs | `status_history`, `audit_log`, and `escalation_log` have `SELECT, INSERT` privileges ONLY. Verified via unit test `test_app_user_cannot_update_or_delete_status_history`. |
| **Relational Base Tables** | Exactly 16 tables in 3NF | Verified via `SHOW FULL TABLES WHERE Table_type = 'BASE TABLE'` (16 tables). |
| **Analytical Views** | 7 views | Verified via `SHOW FULL TABLES WHERE Table_type = 'VIEW'` (7 views). |
| **Automated Escalation** | `EVERY 30 MINUTE` interval | Event `evt_escalation_check` confirmed ENABLED. Procedure uses formula `ep.max_hours * (c.escalation_level + 1)`. |
| **Environment Secrets** | Passwords/keys out of VCS | Confirmed `.env` is gitignored and 0 commits in `git log --all -- .env`. Default fallback passwords emptied from `config.py`. |
| **Horizontal Data Isolation** | Student complaint privacy | Verified live: Student attempting to query another student's complaint receives HTTP 403. |
| **Role-Based Access Control** | 5 distinct roles | 11 RBAC constraint checks verified in `e2e_live.py`. |
