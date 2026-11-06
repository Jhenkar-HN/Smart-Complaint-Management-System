# System Architecture

## Smart Campus Resource & Complaint Management System

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                        PRESENTATION LAYER                        │
│                                                                   │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │              Flutter Mobile Application                  │   │
│  │  • Android (iOS-ready)                                   │   │
│  │  • Provider/Riverpod State Management                    │   │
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
│  │  • CORS, Rate Limiting                                   │   │
│  │  • OpenAPI/Swagger Docs (/docs)                          │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              ↓                                   │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ 7 Routers: Auth, Campus, Complaints, Analytics,         │   │
│  │            NLP, Notifications, Admin                    │   │
│  └─────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
                    ↓                           ↓
┌─────────────────────────────┐   ┌────────────────────────────┐
│      BUSINESS LOGIC         │   │      NLP MODULE            │
│                             │   │                            │
│  • Security (bcrypt, JWT)   │   │  • TF-IDF Vectorizer       │
│  • File Upload Validation   │   │  • Logistic Regression     │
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
│  │  • Procedures (4)            │  │  • notification_log     │ │
│  │  • Events (escalation, 30m)  │  │  • nlp_results          │ │
│  │  • Views (7)                 │  │                         │ │
│  │  • Indexes (15+)             │  │  Flexible schema for    │ │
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
- Flutter SDK 3.0+
- Dart language
- Provider/Riverpod for state management
- dio/http for API calls
- flutter_secure_storage for token storage
- image_picker for camera/gallery
- fl_chart for analytics visualizations
- firebase_messaging for push notifications (optional)

**Architecture Pattern:**
- Repository pattern for data access
- Provider for dependency injection
- Separate UI, business logic, and data layers

**Key Screens by Role:**

*Student/Faculty:*
- Login/Register
- Home (My Complaints list)
- Create Complaint (cascading dropdowns, photo, NLP suggest)
- Complaint Detail (timeline, photos, feedback)
- Feedback screen (rating, accept/reject)

*Maintenance Staff:*
- Assigned Complaints list
- Update Status (remarks, completion photo)
- Workload dashboard

*Authority/Admin:*
- All Complaints (filters)
- Assign/Reassign complaints
- Analytics Dashboard (charts)
- Escalated Complaints view
- User Management (admin)

### 2. API Layer: FastAPI

**Framework:** FastAPI (async-capable, auto-documented)

**Key Features:**
- **OpenAPI Documentation**: Auto-generated at `/docs` (Swagger UI) and `/redoc`
- **Dependency Injection**: Auth, DB connections, role checking
- **Middleware**: CORS, logging, exception handling
- **Validation**: Pydantic models for request/response
- **Security Headers**: HTTPS-ready, security best practices

**Authentication Flow:**
1. Client sends credentials to `/auth/login`
2. Server validates against MySQL (bcrypt verification)
3. JWT token generated with user claims (user_id, role, email)
4. Token returned to client
5. Client includes token in Authorization header for protected routes
6. Dependency validates token, checks role permissions

**Endpoints:**

*Authentication (`/auth`):*
- `POST /auth/register` - User registration
- `POST /auth/login` - Login and get JWT token
- `GET /auth/me` - Get current user info
- `POST /auth/device-token` - Register FCM token

*Campus Data (`/campus`):*
- `GET /buildings` - List all buildings
- `GET /buildings/{id}/floors` - Floors in a building
- `GET /floors/{id}/rooms` - Rooms on a floor
- `GET /rooms/{id}/assets` - Assets in a room

*Complaints (`/complaints`):*
- `POST /complaints` - Create (with optional photo)
- `GET /complaints` - List (filtered by role)
- `GET /complaints/{id}` - Detailed view with history & photos
- `POST /complaints/{id}/assign` - Assign to staff (admin/authority)
- `PATCH /complaints/{id}/priority` - Update priority (admin/authority)
- `PATCH /complaints/{id}/status` - Update status (assigned staff/authority)
- `POST /complaints/{id}/feedback` - Submit feedback (reporter)
- `POST /complaints/{id}/completion-photo` - Upload photo (staff)
- `GET /complaints/{id}/photos` - List complaint photos

*Analytics (`/analytics`):*
- `GET /analytics/stats` - Overall statistics
- `GET /analytics/buildings` - Per-building metrics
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
- `PATCH /admin/users/{id}/status` - Activate or deactivate user
- `GET /admin/rooms` - List rooms with building/incharge details
- `POST /admin/rooms` - Create new campus room
- `POST /admin/assets` - Create new campus asset
- `PATCH /admin/assets/{id}/status` - Update asset working status
- `GET /admin/stats` - System overview metrics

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
- **Interface**: Notifier abstract class
- **Implementations**:
  - `FirebaseNotifier`: FCM push notifications (production)
  - `LogNotifier`: Console + MongoDB logs (development)
- **Events**: Status change, assignment, escalation, feedback
- **Delivery**: To reporter, assigned staff, authority (on escalation)

**Activity Logger:**
- Logs all API requests to MongoDB
- Fields: user_id, action, endpoint, IP, timestamp
- Non-blocking (failures don't break requests)

**NLP Module:**
- **Training**: scikit-learn pipeline with TF-IDF + LogisticRegression
- **Inference**: predict.py with loaded models
- **Features**:
  1. Category classification (6 categories)
  2. Priority detection (keyword-based urgency)
  3. Fuzzy room/asset matching (rapidfuzz)
- **Storage**: Model files in nlp/models/, results in MongoDB

### 4. Data Layer

#### MySQL 8.0 (Relational - System of Record)

**Schema Design:**
- 16 tables in Third Normal Form (3NF) (plus 4 MongoDB collections)
- Surrogate keys (INT AUTO_INCREMENT)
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

**Stored Procedures (4):**
1. `assign_complaint(complaint_id, staff_id, admin_id, remarks)` - Transactional assignment
2. `update_complaint_status(complaint_id, new_status, user_id, remarks)` - Status update
3. `close_complaint(complaint_id, user_id, rating, comment, accept)` - Feedback + close/reopen
4. `run_escalation_check()` - Find and escalate overdue complaints

**Event:**
- `evt_escalation_check` - Runs every 30 minutes, calls `run_escalation_check()`

**Views (7):**
1. `open_complaints_by_building` - Open count per building
2. `staff_workload` - Active/resolved/closed per staff
3. `recurring_faults_per_asset` - Assets with 3+ complaints
4. `avg_resolution_time_by_building` - Performance metrics
5. `avg_resolution_time_by_category` - Category performance
6. `escalated_complaints` - All escalated complaints
7. `complaint_detail_v` - Complete complaint info (used by API)

**Indexes (15+):**
- Foreign keys: complaint(room_id, asset_id, reporter_id, category_id)
- Status queries: complaint(status, priority, created_at)
- Assignment queries: assignment(staff_id, complaint_id, is_active)
- History queries: status_history(complaint_id, changed_at)
- Composite: complaint(status, priority, created_at) for escalation

**Transaction Management:**
- Stored procedures use START TRANSACTION ... COMMIT/ROLLBACK
- Error handling with SIGNAL SQLSTATE '45000'
- Atomic operations for multi-step workflows

**Security:**
- Separate accounts: app_user (minimal grants), migration_admin (full), readonly_user
- No SUPER privilege for application user
- GRANTs only on needed tables and procedures

#### MongoDB 6.0 (NoSQL - Logs & Metadata)

**Collections:**

1. **activity_logs**: API request audit trail
   - Fields: user_id, action, endpoint, ip, timestamp
   - Indexes: user_id, timestamp, (user_id, timestamp)

2. **attachment_metadata**: Photo metadata
   - Fields: complaint_id, kind (report/completion), filename, original_name, size, mime, storage_path, uploaded_by, timestamp
   - Indexes: complaint_id, uploaded_by, (complaint_id, kind)

3. **notification_log**: Notification history
   - Fields: user_id, complaint_id, title, body, channel, status, timestamp
   - Indexes: user_id, complaint_id, timestamp, (user_id, timestamp)

4. **nlp_results**: AI predictions
   - Fields: complaint_id, predicted_category, confidence, suggested_priority, detected_room, detected_asset, model_version, overridden_by_user
   - Index: complaint_id

**Rationale for MongoDB:**
- Flexible schema for logs (fields may evolve)
- High write throughput for activity logging
- Metadata that doesn't require joins
- Optional/experimental features (NLP results)
- System continues working if MongoDB is down

### 5. File Storage

**Current Implementation:**
- Local filesystem: `uploads/` directory
- Filenames: UUID4 hex + extension (e.g., `a3f8e2d1...c9b0.jpg`)
- Metadata in MongoDB (original filename, size, mime)
- Security: Type validation, size limit, path traversal prevention

**Production Recommendations:**
- Cloud storage: AWS S3, Google Cloud Storage, Azure Blob
- CDN for photo serving
- Signed URLs for secure access
- Automatic backups and versioning

---

## Data Flow Examples

### Example 1: Create Complaint with Photo

```
1. User (Student) → Mobile App
   - Select Building → Floor → Room → Asset
   - Write description, select priority
   - Take photo
   - Submit

2. Mobile App → API
   - POST /complaints (multipart/form-data)
   - Headers: Authorization: Bearer <jwt_token>
   - Body: room_id, asset_id, category, description, priority, photo file

3. API → Business Logic
   - Validate JWT (get user_id, role)
   - Validate input (Pydantic)
   - Validate photo (type, size, MIME)

4. API → MySQL
   - BEGIN TRANSACTION
   - INSERT INTO complaint (reporter_id, room_id, asset_id, ...)
   - Trigger: trg_complaint_after_insert → INSERT status_history
   - Trigger: trg_complaint_mark_asset_faulty → UPDATE asset SET working_status='faulty'
   - COMMIT

5. API → File System
   - Generate UUID filename
   - Save file to uploads/

6. API → MongoDB
   - INSERT INTO attachment_metadata (complaint_id, filename, ...)

7. API → Notifier
   - Log notification in MongoDB
   - (Optional) Send FCM to admin/authority

8. API → Mobile App
   - Response: 201 Created, complaint details (JSON)

9. Mobile App → User
   - Show success message
   - Navigate to complaint detail screen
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

3. Next API Request (any endpoint, any user)
   - Notifier checks for new escalations in MongoDB
   - Sends notification to authority user

4. Authority User
   - Receives notification (FCM or on next app open)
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
     - INSERT INTO feedback (complaint_id, rating, comment)
     - IF accept:
       - UPDATE complaint SET status='closed', closed_at=NOW()
       - Trigger: trg_complaint_restore_asset → UPDATE asset SET working_status='working' (if no other open complaints)
     - ELSE:
       - UPDATE complaint SET status='reopened'
     - INSERT INTO audit_log
     - COMMIT

4. API → Notifier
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
- bcrypt password hashing (cost factor 12)
- Tokens stored in flutter_secure_storage (encrypted)

### Authorization
- Role-Based Access Control (RBAC)
- Every protected endpoint has role dependency
- Roles: student, faculty, maintenance_staff, authority, admin

### Input Validation
- Pydantic schemas for all requests
- Field-level validators (email, length, regex)
- Type checking (int, enum, datetime)

### SQL Injection Prevention
- 100% parameterized queries
- mysql.connector with %s placeholders
- No f-strings or string concatenation in SQL

### File Upload Security
- Extension whitelist (jpg, jpeg, png)
- MIME type verification (magic bytes)
- Size limit (10MB default)
- Random UUID filenames (no user input)
- Path traversal prevention (sanitize_filename)

### API Security
- CORS configured (specific origins)
- Rate limiting on /auth/login
- HTTPS in production
- No sensitive data in logs

### Database Security
- Least-privilege accounts
- Connection pooling with max connections
- Audit trail (audit_log table)
- Encrypted connections (TLS) in production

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

### Performance Optimizations
- Database connection pooling (10 connections)
- Index optimization (EXPLAIN analysis)
- View caching (materialized views for analytics)
- Lazy loading in Flutter (pagination)
- Background tasks for heavy NLP operations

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
| **Mobile** | Flutter | Cross-platform (Android/iOS), hot reload, rich UI, single codebase |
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
- ✅ **Production Readiness**: Security, error handling, logging, monitoring hooks
