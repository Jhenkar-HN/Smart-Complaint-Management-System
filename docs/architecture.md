# System Architecture

## Smart Campus Resource & Complaint Management System

---

## Architecture Overview

[Architecture diagram](../report/figures/fig1_architecture.png) · [Mobile setup](../mobile/README.md) · [Live database demo](../README.md#live-database-demo)

The [registration DFD](../report/figures/dfd_level2_register.png) follows the reporter's input through validation and storage. The [assignment DFD](../report/figures/dfd_level2_assign.png) shows how an authority allocates work. See the [lifecycle](lifecycle.md) for the allowed transitions.

```
┌─────────────────────────────────────────────────────────────────┐
│                        PRESENTATION LAYER                        │
│                                                                   │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │              Flutter Mobile Application                  │   │
│  │  • Android and web                                       │   │
│  │  • Provider State Management                             │   │
│  │  • Role-based UI (Student/Faculty/Staff/Authority/Admin) │   │
│  │  • Image Picker, Charts (fl_chart), FCM                  │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              ↓ HTTP/REST                         │
└─────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────┐
│                         API LAYER                                │
│                                                                   │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │                FastAPI REST API                          │   │
│  │  • JWT Authentication (Bearer tokens)                    │   │
│  │  • Role-Based Access Control (RBAC)                      │   │
│  │  • Pydantic Validation                                   │   │
│  │  • CORS, Failed-Login Rate Limiting                      │   │
│  │  • OpenAPI/Swagger Docs (/docs)                          │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              ↓                                   │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ 8 Routers: Auth, Campus, Complaints, Analytics,         │   │
│  │            NLP, Notifications, Admin, Files             │   │
│  └─────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
                    ↓                           ↓
┌─────────────────────────────┐   ┌────────────────────────────┐
│      BUSINESS LOGIC         │   │      NLP MODULE            │
│                             │   │                            │
│  • Security (bcrypt, JWT)   │   │  • TF-IDF Vectorizer       │
│  • File Upload Validation   │   │  • SVM and logistic models │
│  • Notification Service     │   │  • Fuzzy Matching          │
│  • Activity Logging         │   │  • Priority Detection      │
└─────────────────────────────┘   └────────────────────────────┘
            ↓                                   ↓
┌─────────────────────────────────────────────────────────────────┐
│                         DATA LAYER                               │
│                                                                   │
│  ┌──────────────────────────────┐  ┌─────────────────────────┐ │
│  │         MySQL 8.0/8.4        │  │     MongoDB 6.0/9.0     │ │
│  │  (System of Record)          │  │   (Logs & Metadata)     │ │
│  │                              │  │                         │ │
│  │  • 3NF Schema (16 tables)    │  │  • activity_logs        │ │
│  │  • Triggers (6)              │  │  • attachment_metadata  │ │
│  │  • Procedures (5)            │  │  • notification_log     │ │
│  │  • Events (escalation, 30m)  │  │  • nlp_results          │ │
│  │  • Views (8)                 │  │                         │ │
│  │  • Indexes (27)              │  │  Flexible schema for    │ │
│  │  • Transactions (ACID)       │  │  unstructured data      │ │
│  │  • Referential Integrity     │  │                         │ │
│  └──────────────────────────────┘  └─────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
                                ↓
┌─────────────────────────────────────────────────────────────────┐
│                    FILE STORAGE LAYER                            │
│                                                                   │
│  • Local Filesystem (uploads/)                                   │
│  • Random UUIDs for filenames                                    │
│  • MIME type validation                                          │
│  • Size limits enforced                                          │
│  • Production: Cloud storage (S3/GCS)                            │
└─────────────────────────────────────────────────────────────────┘
```

---

## Component Details

### 1. Presentation Layer: Flutter Mobile App

**Technology Stack:**
- Flutter (tested with 3.47.9 / Dart 3.13.7)
- Provider for state management
- `http` package for API calls
- flutter_secure_storage for token storage
- image_picker for camera/gallery
- fl_chart for analytics visualizations
- firebase_messaging for push notifications (optional)

**Code Structure:**
- `screens/` for UI, `providers/` for state, `services/api_service.dart` for all HTTP calls, `models/` for JSON parsing

**Key Screens by Role:**

*Student/Faculty:*
- Login/Register
- Home (My Complaints list)
- Create Complaint (cascading dropdowns, photo, NLP suggest)
- Complaint Detail (timeline, photos, feedback)
- Feedback dialog in complaint detail (rating and acceptance decision)

*Maintenance Staff:*
- Assigned Complaints list
- Update Status (remarks, completion photo)

*Authority/Admin:*
- All Complaints (filters)
- Assign/Reassign complaints
- Analytics dashboard with workload, room and building counts, and recurring faults. The Recurring Faults heading wraps on narrow phones.
- Escalated Complaints view
- User, room and asset management (admin)

### 2. API Layer: FastAPI

**Framework:** FastAPI (async-capable, auto-documented)

**Key Features:**
- **OpenAPI Documentation**: Auto-generated at `/docs` (Swagger UI) and `/redoc`
- **Dependency Injection**: Authentication and role checking
- **Middleware**: CORS, `ConnectionReleaseMiddleware` (returns every MySQL connection to the pool when a request ends)
- **Validation**: Pydantic models for request/response

**Authentication Flow:**
1. Client sends credentials to `/auth/login`
2. Server validates against MySQL (bcrypt verification)
3. JWT token generated with user claims (user_id, role, email)
4. Token returned to client
5. Client includes token in Authorization header for protected routes
6. Dependency validates token, checks role permissions

**HTTP operations**

The eight routers register 41 operations, including two alternative photo upload paths. The application also serves `/` and `/health`. See the [local OpenAPI documentation](http://localhost:8000/docs) while the API is running.

*Authentication (`/auth`):*
- `POST /auth/register` - Self-registration (student and faculty only)
- `POST /auth/login` - Login and get JWT token
- `GET /auth/me` - Get current user info
- `POST /auth/device-token` - Register FCM token
- `DELETE /auth/device-token` - Remove token on logout

*Campus Data (`/campus`):*
- `GET /campus/buildings` - List all buildings
- `GET /campus/buildings/{id}/floors` - Floors in a building
- `GET /campus/floors/{id}/rooms` - Rooms on a floor
- `GET /campus/rooms/{id}/assets` - Assets in a room

*Complaints (`/complaints`):*
- `POST /complaints` - Create a complaint. The mobile app uploads an optional photo separately.
- `GET /complaints` - List (filtered by role)
- `GET /complaints/{id}` - Detailed view with history & photos
- `POST /complaints/{id}/assign` - Assign to staff (admin/authority)
- `PATCH /complaints/{id}/priority` - Update priority (admin/authority)
- `PATCH /complaints/{id}/status` - Move to in_progress or resolved (assigned staff/authority/admin)
- `POST /complaints/{id}/feedback` - Submit feedback (reporter)
- `POST /complaints/{id}/photos` - Upload report or completion photo (anyone who can see the complaint; completion photos only by assigned staff/authority/admin)
- `POST /complaints/{id}/completion-photo` - Upload completion photo (assigned staff/authority/admin)

- `POST /complaints/upload-photo/{id}` and `POST /complaints/{id}/upload-photo` accept the same multipart upload as `/complaints/{id}/photos`.

*Files:*
- `GET /uploads/{filename}` - Download a photo (requires a token and access to its complaint)

*Analytics (`/analytics`):*
- `GET /analytics/stats` - Overall statistics
- `GET /analytics/buildings` - Per-building metrics
- `GET /analytics/rooms` - Complaints per room
- `GET /analytics/staff-workload` - Staff performance
- `GET /analytics/recurring-faults` - Assets with 3+ complaints
- `GET /analytics/escalations` - Escalated complaints
- `POST /analytics/run-escalation-check` - Manual trigger

*NLP Suggestions (`/nlp`):*
- `POST /nlp/suggest` - Auto-suggest category, priority, room, and asset
- `GET /nlp/health` - Check NLP model availability

*Notifications (`/notifications`):*
- `GET /notifications` - List user notifications
- `PATCH /notifications/{id}/read` - Mark single notification as read
- `PATCH /notifications/{id}` - Update notification read state

*Admin Management (`/admin`):*
- `GET /admin/users` - List registered users with role/status filters
- `POST /admin/users` - Create an account with any role
- `PATCH /admin/users/{id}/status` - Activate or deactivate user
- `GET /admin/rooms` - List rooms with building/incharge details
- `POST /admin/rooms` - Create new campus room
- `GET /admin/assets` - List assets with filters
- `POST /admin/assets` - Create new campus asset
- `PATCH /admin/assets/{id}/status` - Update asset working status

*System Endpoints:*
- `GET /` - Root service metadata
- `GET /health` - Comprehensive MySQL & MongoDB health check

### 3. Business Logic Layer

**Security Module:**
- Password hashing: bcrypt with salt
- JWT generation/verification: python-jose
- Token expiry: 24 hours default
- File validation: extension, MIME, size checks
- Input sanitization: Pydantic validators

**Notification Service:**
- **Interface**: `Notifier` abstract class in `backend/app/services/notifier.py`
- **Implementations**:
  - `FirebaseNotifier`: FCM push, used only when `FIREBASE_CREDENTIALS_PATH` is set
  - `LogNotifier`: Default. No push is sent; the MongoDB in-app list is the only channel
- **Events**: Status change, assignment, escalation, feedback
- **Delivery**: To reporter, assigned staff, authority (on escalation). Runs after commit, on a background thread, and errors are caught, so it cannot affect the transaction

**Activity Logger:**
- Logs key actions to MongoDB (login, register, create complaint, assign, status change, feedback, photo upload, admin changes). It does not log every request.
- Fields: user_id, action, entity, entity_id, details, ts
- Failures are caught and logged, so they never break the request

**NLP Module:**
- **Training**: Five-fold category model selection by macro F1. The selected pipeline bundles location cleaning, word and character TF-IDF and a calibrated linear SVM in `category.pkl`.
- **Inference**: predict.py with loaded models
- **Features**:
  1. Category classification (6 categories). Below 60% confidence the app asks for confirmation or a manual category.
  2. Priority suggestion (TF-IDF + Logistic Regression, safety rules can only raise it to high)
  3. Fuzzy room/asset matching (rapidfuzz)
- **Storage**: Model files in nlp/models/, results in MongoDB

### 4. Data Layer

#### MySQL 8.0 (Relational - System of Record)

**Schema Design:**
- 16 tables in Third Normal Form (3NF) (plus 4 MongoDB collections)
- 14 auto-increment keys, a shared faculty/user key and a priority key for escalation policy
- Foreign keys with referential integrity
- Check constraints, unique constraints
- ENUMs for fixed value sets

**Triggers (6):**
1. `trg_complaint_after_insert` - Create initial status_history
2. `trg_complaint_before_update` - Validate status transitions
3. `trg_complaint_after_update` - Log status changes
4. `trg_complaint_validate_asset` - Ensure asset belongs to room
5. `trg_complaint_mark_asset_faulty` - Set asset status on complaint
6. `trg_complaint_restore_asset` - Restore asset when complaint closed

**Stored Procedures (5, all SQL SECURITY DEFINER):**
1. `assign_complaint(complaint_id, staff_id, admin_id, remarks)` - Transactional assignment
2. `update_complaint_status(complaint_id, new_status, user_id, remarks)` - Status update
3. `close_complaint(complaint_id, user_id, rating, comment, accept)` - Feedback + close/reopen
4. `run_escalation_check()` - Find and escalate overdue complaints
5. `update_complaint_priority(complaint_id, priority, user_id)` - Audited priority change

**Event:**
- `evt_escalation_check` - Runs every 30 minutes, calls `run_escalation_check()`

**Views (8):**
1. `open_complaints_by_building` - Open count per building
2. `staff_workload` - Active/resolved/closed per staff
3. `recurring_faults_per_asset` - Assets with 3+ complaints
4. `avg_resolution_time_by_building` - Performance metrics
5. `avg_resolution_time_by_category` - Category performance
6. `escalated_complaints` - All escalated complaints
7. `complaint_detail_v` - Complete complaint info (used by API)
8. `complaints_per_room` - Total and open complaints per room

**Indexes (27 named indexes in `sql/indexes.sql`):**
- Separate indexes cover complaint room, asset and reporter IDs.
- Assignment has separate indexes for staff ID, complaint ID and active status.
- History has separate indexes for complaint ID and change time.
- Composite indexes cover `complaint(status, priority, created_at)` and `audit_log(entity, entity_id)`. See [all index definitions](../sql/indexes.sql).

**Transaction Management:**
- Stored procedures use START TRANSACTION ... COMMIT/ROLLBACK
- Error handling with SIGNAL SQLSTATE '45000'
- Atomic operations for multi-step workflows

**Security:**
- Separate accounts: app_user (minimal grants), migration_admin (full), readonly_user
- app_user has NO UPDATE on complaint, assignment or feedback: those change only through DEFINER procedures
- app_user has column-level UPDATE only: users(status), asset(working_status), device_token(platform, updated_at)

#### MongoDB 6.0 (NoSQL - Logs & Metadata)

**Collections:**

1. **activity_logs**: Audit trail of key user actions
   - Fields: user_id, action, entity, entity_id, details, ts
   - Indexes: user_id, ts, (user_id, ts)

2. **attachment_metadata**: Photo metadata
   - Fields: complaint_id, kind (report/completion), filename, original_name, size, mime, storage_path, uploaded_by, ts
   - Indexes: complaint_id, uploaded_by, (complaint_id, kind)

3. **notification_log**: Notification history
   - Fields: user_id, complaint_id, title, message, type, read, ts
   - Indexes: user_id, complaint_id, ts, (user_id, ts) and a sparse escalation_id index

4. **nlp_results**: AI predictions
   - Fields: user_id, complaint_id (null: suggestions run before the complaint exists), text, predicted_category, confidence, suggested_priority, detected_room, detected_asset, ts
   - Index: complaint_id

**Rationale for MongoDB:**
- Flexible schema for logs (fields may evolve)
- High write throughput for activity logging
- Metadata that doesn't require joins
- Optional/experimental features (NLP results)
- Core MySQL workflows remain available during a MongoDB outage. Notification history needs MongoDB.

### 5. File Storage

**Current Implementation:**
- Local filesystem: `backend/uploads/` directory
- Filenames: UUID4 hex + extension (e.g., `a3f8e2d1...c9b0.jpg`)
- Metadata in MongoDB (original filename, size, mime), with a local JSON index as fallback
- Security: Type and magic-byte validation, size limit, random names, and photos served only through an authorized route (`GET /uploads/{filename}`)

**Production Recommendations:**
- Cloud storage: AWS S3, Google Cloud Storage, Azure Blob
- CDN for photo serving
- Signed URLs for secure access
- Automatic backups and versioning

---

## Data Flow Examples

### Example 1: Create Complaint with Photo

```
1. The reporter selects a room and optionally an asset and photo.
2. Flutter sends POST /complaints with the room, optional asset, category,
   description and priority. The API checks the token and validates the input.
3. MySQL checks that the asset belongs to the room, inserts the complaint,
   records the initial status and marks the selected asset faulty.
4. The API returns 201 with the complaint ID after commit.
5. If the reporter selected a photo, Flutter sends a separate multipart
   POST /complaints/upload-photo/{id}?photo_type=report.
6. The server checks access, file type and size, saves the file under
   backend/uploads/ and records metadata with a local fallback.
   A failed upload leaves the committed complaint in place.
```

### Example 2: Automatic Escalation

```
1. MySQL Event Scheduler (every 30 minutes)
   - CALL run_escalation_check()

2. Stored Procedure run_escalation_check()
   - SELECT complaints WHERE:
     - status NOT IN ('resolved', 'closed')
     - age_hours > (escalation_policy.max_hours * (complaint.escalation_level + 1))
     - not already escalated at next level
   - FOR EACH overdue complaint:
     - UPDATE complaint SET escalation_level = escalation_level + 1
     - INSERT INTO escalation_log (complaint_id, level, escalated_to)
     - INSERT INTO status_history (remarks = 'Escalated to level X')
     - INSERT INTO audit_log

3. API background task (every 60 seconds; MySQL itself cannot call FCM)
   - Reads recent escalation_log rows not yet in MongoDB notification_log
   - Records an in-app notification for the authority and attempts a push

4. Authority User
   - Receives a push (if FCM is configured) or sees it in the in-app list
   - Views escalated complaints list
   - Takes action (reassign, change priority, etc.)
```

### Example 3: Feedback and Close

```
1. Reporter (Student) → Mobile App
   - View resolved complaint
   - Tap "Give Feedback"
   - Select rating (1-5 stars)
   - Write comment
   - Select "Accept" or "Reject"
   - Submit

2. Mobile App → API
   - POST /complaints/{id}/feedback
   - Body: { rating: 5, comment: "Fixed well", accept: true }

3. API → MySQL
   - CALL close_complaint(complaint_id, user_id, rating, comment, accept)
   - Stored Procedure:
     - BEGIN TRANSACTION
     - Insert feedback or update the existing row on a later review
     - IF accept:
       - UPDATE complaint SET status='closed', closed_at=NOW()
       - Trigger: trg_complaint_restore_asset → UPDATE asset SET working_status='working' (if no other open complaints)
     - ELSE:
       - UPDATE complaint SET status='reopened'
     - INSERT INTO audit_log
     - COMMIT

4. API → Notifier (after commit)
   - Notify assigned staff of feedback

5. API → Mobile App
   - Response: 200 OK, { message: "Feedback submitted, complaint closed" }

6. Mobile App → User
   - Show success
   - Update complaint status in UI
```

---

## Security Architecture

### Authentication
- JWT tokens with 24-hour expiry
- bcrypt password hashing (passlib default, cost factor 12)
- Tokens stored in flutter_secure_storage (also mirrored to shared_preferences as a web fallback)
- The API refuses to start without a real SECRET_KEY (at least 32 characters, not the placeholder)

### Authorization
- Role-Based Access Control (RBAC)
- Every protected endpoint requires a token; roles and per-complaint ownership are checked on the server
- Self-registration can only create student or faculty accounts
- Roles: student, faculty, maintenance_staff, authority, admin

### Input Validation
- Pydantic schemas for request bodies
- Field-level validators (email, length, regex)
- Type checking (int, enum, datetime)

### SQL Injection Prevention
- 100% parameterized queries
- mysql.connector with %s placeholders
- Bind user-supplied values separately from SQL clause construction

### File Upload Security
- Extension whitelist (jpg, jpeg, png)
- MIME type verification (magic bytes)
- Size limit (10MB default)
- Random UUID filenames (no user input)
- Photos served only by an authorized route that accepts stored names only

### API Security
- CORS configured (specific origins)
- Rate limit on failed logins (per client + email, in memory)
- HTTP only in this project; HTTPS would be required in production

### Database Security
- Least-privilege accounts
- Connection pooling with max connections
- Audit trail (audit_log table)

---

## Scalability Considerations

### Current Architecture (Single Server)
- MySQL + MongoDB + API on one host
- Suitable for campus deployment (~1000 users)

### Horizontal Scaling Path
1. **API Layer**: Multiple API instances behind load balancer
2. **Database**: MySQL read replicas, MongoDB replica set
3. **File Storage**: Move to S3/GCS with CDN
4. **Caching**: Redis for session tokens, frequent queries
5. **Message Queue**: RabbitMQ/Kafka for async notifications

### Performance
- In place: database connection pooling (10 connections), indexes checked with EXPLAIN
- Possible future work: cached analytics, pagination in the app (the list endpoint returns at most 100 rows)

---

## Deployment Architecture

### Development
```
Laptop/Workstation
├── MySQL (local or Docker)
├── MongoDB (local or Docker)
├── FastAPI (uvicorn --reload)
└── Flutter (emulator or device)
```

### Production (Recommended)
```
Cloud Provider (AWS/GCP/Azure)
├── Application Server(s)
│   ├── FastAPI (Gunicorn + Uvicorn workers)
│   ├── Nginx (reverse proxy, SSL termination)
│   └── Supervisor/systemd (process management)
├── Database Server(s)
│   ├── MySQL 8.0 (managed service: RDS/Cloud SQL)
│   └── MongoDB (managed service: Atlas)
├── Storage
│   └── S3/GCS (photos)
└── Monitoring
    ├── Application logs (CloudWatch/Stackdriver)
    ├── Database metrics
    └── Uptime monitoring
```

---

## Technology Justification

| Component | Technology | Justification |
|-----------|-----------|---------------|
| **Mobile** | Flutter | Android and browser clients share the same screens and API service |
| **Backend** | FastAPI | Modern async framework, auto-docs, Pydantic validation, fast |
| **MySQL** | 8.0 | ACID transactions, triggers/procedures, mature, course requirement |
| **MongoDB** | 6.0 | Flexible schema for logs, high write throughput, optional features |
| **Python** | 3.11+ | Rich ecosystem (scikit-learn, FastAPI), readable, productive |
| **JWT** | python-jose | Stateless auth, mobile-friendly, industry standard |
| **NLP** | scikit-learn | Proven ML library, simple to train/deploy, no GPU needed |

---

## Conclusion

This architecture demonstrates:
- ✅ **Separation of Concerns**: Clear layers with defined responsibilities
- ✅ **Scalability**: Can grow from single-server to distributed
- ✅ **Security**: Defense in depth with multiple security layers
- ✅ **Maintainability**: Modular design, documented interfaces
- ✅ **Academic Rigor**: Full SQL feature demonstration (triggers, procedures, events, views, 3NF)
