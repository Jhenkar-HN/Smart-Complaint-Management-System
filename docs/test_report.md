# Comprehensive Test & Verification Report

**Smart Campus Resource & Complaint Management System**  
**Date**: November 5, 2026  
**Environment**: Windows 11, PowerShell, Python 3.13.14, MySQL Server 8.4, MongoDB Community 9.0.4  

---

## 1. Executive Summary

This report documents the verification, hardening, and testing performed across the entire system. All components were evaluated against production requirements:
- **Relational Integrity & Procedures (MySQL 8.4)**: 3NF schema, 6 triggers, 4 stored procedures, least-privilege security model (`app_user`), and event scheduler escalation.
- **Document & Metadata Store (MongoDB 9.0.4)**: Activity logs, attachment metadata, notification logs, and NLP results logging with non-fatal fallback.
- **FastAPI Backend**: JWT authentication, RBAC authorization, rate limiting, SQL injection defense, file upload security, and RESTful lifecycle management.
- **NLP & Entity Extraction**: Expanded balanced dataset (415 rows), TF-IDF + Logistic Regression category classifier, rule-based priority engine, and rapidfuzz room/asset entity matcher.

**Test Results Summary**:
- **Pytest Suite**: **29 passed**, 0 failed (10.10s execution time)
- **Held-Out NLP Test Split Accuracy**: **83.13%** (69/83 on 415-row balanced dataset)
- **Realistic NLP Benchmark Accuracy (30 samples)**:
  - Category Classification: **96.7%** (29/30)
  - Priority Detection: **96.7%** (29/30)
  - Room Entity Matching: **100.0%** (30/30)
  - Asset Entity Matching: **86.7%** (26/30)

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
collecting ... collected 29 items

tests/test_api.py::test_root_and_health PASSED                           [  3%]
tests/test_api.py::test_auth_logins_all_roles PASSED                     [  6%]
tests/test_api.py::test_auth_login_invalid_credentials PASSED            [ 10%]
tests/test_api.py::test_campus_endpoints PASSED                          [ 13%]
tests/test_api.py::test_complaint_lifecycle_workflow PASSED              [ 17%]
tests/test_api.py::test_analytics_endpoints PASSED                       [ 20%]
tests/test_api.py::test_nlp_suggest_endpoint PASSED                      [ 24%]
tests/test_api.py::test_rbac_forbidden_endpoints_and_student_isolation PASSED [ 27%]
tests/test_api.py::test_sql_injection_defense PASSED                     [ 31%]
tests/test_api.py::test_upload_validation_wrong_type_and_oversize PASSED [ 34%]
tests/test_api.py::test_notifications_endpoints_and_patch_mark_read PASSED [ 37%]
tests/test_api.py::test_mongo_failure_is_non_fatal PASSED                [ 41%]
tests/test_database.py::test_schema_tables_exist PASSED                  [ 44%]
tests/test_database.py::test_trigger_invalid_status_transition PASSED    [ 48%]
tests/test_database.py::test_trigger_asset_room_validation PASSED        [ 51%]
tests/test_database.py::test_procedure_assign_complaint_invalid_role PASSED [ 55%]
tests/test_database.py::test_procedure_assign_and_lifecycle PASSED       [ 58%]
tests/test_database.py::test_views_return_data PASSED                    [ 62%]
tests/test_database.py::test_assign_complaint_rollback_leaves_state_unchanged PASSED [ 65%]
tests/test_database.py::test_closed_at_set_on_close_and_status_history_written_by_trigger PASSED [ 68%]
tests/test_database.py::test_escalation_via_run_escalation_check PASSED  [ 72%]
tests/test_nlp.py::test_model_files_exist PASSED                         [ 75%]
tests/test_nlp.py::test_predict_category_electrical PASSED               [ 79%]
tests/test_nlp.py::test_predict_category_network PASSED                  [ 82%]
tests/test_nlp.py::test_predict_category_plumbing PASSED                 [ 86%]
tests/test_nlp.py::test_detect_priority_levels PASSED                    [ 89%]
tests/test_nlp.py::test_fuzzy_match_room PASSED                          [ 93%]
tests/test_nlp.py::test_fuzzy_match_asset PASSED                         [ 96%]
tests/test_nlp.py::test_suggest_complaint_details PASSED                 [100%]

====================== 29 passed, 45 warnings in 10.10s =======================
```

---

## 3. Test Coverage Breakdown

### A. API & Security Layer (`tests/test_api.py` - 12 Tests)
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

### B. Database & Stored Procedures (`tests/test_database.py` - 9 Tests)
1. **Schema Integrity (`test_schema_tables_exist`)**: Verifies existence of all 15+ relational tables.
2. **Status Transition Trigger (`test_trigger_invalid_status_transition`)**: Verifies trigger `trg_complaint_status_transition` prevents illegal jumps (e.g., `assigned` -> `closed` directly).
3. **Asset Room Validation Trigger (`test_trigger_asset_room_validation`)**: Verifies trigger `trg_asset_room_check` rejects linking an asset to a complaint if the asset is not physically inside the complaint's room.
4. **Procedure Validation (`test_procedure_assign_complaint_invalid_role`)**: Confirms `assign_complaint` procedure raises error when assigning to non-staff user.
5. **Procedure Lifecycle (`test_procedure_assign_and_lifecycle`)**: Verifies atomic status and assignment updates via stored procedure.
6. **Analytics Views (`test_views_return_data`)**: Confirms views (`open_complaints_by_building`, `recurring_faults_per_asset`, etc.) query successfully.
7. **Transaction Rollback Atomicity (`test_assign_complaint_rollback_leaves_state_unchanged`)**:
   - Asserts that if an assignment fails midway, `START TRANSACTION` / `ROLLBACK` leaves the complaint status, assignment table, and status history completely untouched.
8. **Close Trigger & Status History (`test_closed_at_set_on_close_and_status_history_written_by_trigger`)**:
   - Confirms that updating status to `closed` automatically sets `closed_at = NOW()` via trigger and writes an audit row into `status_history`.
9. **Escalation Procedure (`test_escalation_via_run_escalation_check`)**:
   - Backdates an overdue complaint past SLA.
   - Calls `CALL run_escalation_check()`.
   - Confirms `escalation_level = 1`, `escalation_log` contains entry, and re-running immediately does NOT cause double escalation.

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

## 4. NLP Evaluation Report

Executed using: `& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py`

### A. Held-Out Test Split (Category Classifier)
- **Dataset**: `data/complaints_labelled.csv` (Expanded to 415 rows, 6 classes)
- **Split**: 80% Train (332 rows), 20% Test (83 rows)
- **Model**: TF-IDF (1-2 ngrams, min_df=2) + Logistic Regression (balanced class weights)

**Overall Accuracy: 83.13% (69 / 83)**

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

### B. Realistic Benchmark Evaluation (`tests/nlp_samples.csv`)
Evaluated against 30 natural, colloquial, typo-inclusive complaints connected to live MySQL schema (70 rooms, 1397 assets):

| Metric | Accuracy | Correct / Total |
| :--- | :---: | :---: |
| **Category Classification** | **96.7%** | 29 / 30 |
| **Priority Detection** | **96.7%** | 29 / 30 |
| **Room Entity Matching** | **100.0%** | 30 / 30 |
| **Asset Entity Matching** | **86.7%** | 26 / 30 |

#### Sample Evaluation Detail:
1. `Emergency sparks flying from Ceiling Fan 1 in Classroom 101 turn it off immediately`  
   - Category: `electrical` [OK] | Priority: `high` [OK] | Room: `Classroom 101` [OK] | Asset: `Ceiling Fan 1` [OK]
2. `The projector in Classroom 201 display is blurry and flickering during lectures`  
   - Category: `equipment` [OK] | Priority: `medium` [OK] | Room: `Classroom 201` [OK] | Asset: `Projector 1` [OK]
3. `Severe water leak flooding the floor from tap in Classroom Building Floor 1 Washroom`  
   - Category: `plumbing` [OK] | Priority: `high` [OK] | Room: `Classroom Building Floor 1 Washroom` [OK] | Asset: `Tap` [OK]
4. `WiFi router signal is dead and Network Switch not responding in AI Lab`  
   - Category: `network` [OK] | Priority: `medium` [OK] | Room: `AI Lab` [OK] | Asset: `Network Switch` [OK]
5. `AC Unit 1 in Staff Room S101 is leaking water and not cooling properly`  
   - Category: `electrical` [OK] | Priority: `medium` [OK] | Room: `Staff Room S101` [OK] | Asset: `AC Unit 1` [OK]
6. `Critical electric shock hazard from switch board near door in OS Lab urgent`  
   - Category: `electrical` [OK] | Priority: `high` [OK] | Room: `OS Lab` [OK] | Asset: `None` (untracked asset) [OK]
7. `Lab Building Lift is stuck between floors emergency students trapped`  
   - Category: `equipment` [OK] | Priority: `high` [OK] | Room: `Lab Building Lift` [OK] | Asset: `Lift Motor` [OK]

---

## 5. Bugs Found & Fixed During Hardening

| # | Component | Bug Description | Root Cause | Fix Applied |
|---|---|---|---|---|
| 1 | **PyMongo Integration** | `bool(db)` threw `NotImplementedError: Database objects do not implement truth value testing` | PyMongo 4.x removed boolean truth value testing on Database instances. | Changed all `if db:` and `if not db:` to `if db is not None:` and `if db is None:` in `app/db.py`, `app/main.py`, and `app/routers/complaints.py`. |
| 2 | **Database Security** | Registration endpoint threw `INSERT command denied to user 'app_user'@'localhost' for table 'users'` | `sql/security.sql` omitted `INSERT` grant on `users` table, preventing student/faculty signup. | Added `GRANT INSERT ON campus_complaint_db.users TO 'app_user'@'%'` and executed grant in MySQL. |
| 3 | **Escalation Procedure** | Complaints escalated repeatedly every 30 minutes infinitely | In `sql/procedures.sql`, `run_escalation_check` tested elapsed time against fixed SLA instead of multiplying by tier level. | Updated WHERE condition to `TIMESTAMPDIFF(HOUR, c.created_at, NOW()) > (ep.max_hours * (c.escalation_level + 1))`. |
| 4 | **Pydantic Configuration** | API crashed on startup with `ValidationError: Extra inputs are not permitted` | `.env` added `MYSQL_ROOT_PASSWORD` for seed script, but `app/config.py` did not allow extra env vars. | Added `MYSQL_ROOT_PASSWORD: Optional[str] = None` and `extra = "ignore"` to `Settings.Config`. |
| 5 | **Database Seed Script** | `sql/seed.py` failed with `Access denied for user 'root'@'localhost'` | Script used empty password default without loading `.env`. | Added `dotenv.load_dotenv()` and sanitized environment variable resolution in `sql/seed.py`. |
| 6 | **Windows Console Encoding** | `evaluate.py` crashed on Windows with `UnicodeEncodeError: 'charmap' codec can't encode character '\u2713'` | Windows default command prompt cp1252 code page cannot encode Unicode checkmarks. | Replaced Unicode glyphs with ASCII `[OK]` and `[X]` indicators. |
| 7 | **Fuzzy Room Resolution** | "Staff Room S101" matched "Classroom 101" | `fuzz.partial_ratio("101", "s101")` returned 100, prematurely locking in Classroom 101 before longer room name matched. | Implemented word boundary matching `\b101\b` and token length weighting so exact room names take precedence. |
| 8 | **Fuzzy Asset Resolution** | "Switch board" falsely matched "Whiteboard 1" | `partial_ratio` on substring "board" scored 77%+, falsely matching unrelated assets. | Enforced core noun validation and token set intersection before matching. |

---

## 6. Hardening Verification Checklist

- [x] **MongoDB Connectivity**: Verified `/health` reports `mongodb: true`.
- [x] **MongoDB Collections Populated**: Documents verified in `activity_logs`, `attachment_metadata`, `notification_log`, and `nlp_results`.
- [x] **Photo Upload & Retrieval**: Photos upload metadata to MongoDB and list correctly in complaint detail view.
- [x] **Notification Endpoints**: `GET /notifications` and `PATCH /notifications/{id}/read` implemented and tested.
- [x] **MySQL Event Scheduler Persistence**: Configured with `SET PERSIST event_scheduler = ON;`, verified `SHOW VARIABLES LIKE 'event_scheduler'` returns `ON`, and `SHOW EVENTS` confirms `evt_escalation_check` is `ENABLED`.
- [x] **Least Privilege Model**: API runs completely under `app_user` with restricted DML and `EXECUTE` privileges; root account restricted to migrations and seeding.
- [x] **Resilience**: Simulated MongoDB outage verified non-fatal to core complaint workflows.
- [x] **Security**: Parameterized queries immune to SQL injection; RBAC prevents student vertical and horizontal privilege escalation.

