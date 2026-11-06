# Smart Campus Resource & Complaint Management System

**CD252IA - Database Management Systems Course Project**  
**RV College of Engineering - CSE Department**

A comprehensive mobile-first complaint management system for campus facilities with robust database design, SQL/NoSQL integration, NLP-powered suggestions, and real-time notifications.

---

## 📋 Project Overview

### Features
- **Role-Based Access Control**: Student, Faculty, Maintenance Staff, Authority (HOD), Admin
- **Complete Complaint Lifecycle**: Register → Assign → In Progress → Resolved → Feedback → Closed/Reopened
- **Automatic Escalation**: MySQL Event Scheduler escalates overdue complaints to authority
- **NLP Suggestions**: AI-powered category, priority, room, and asset detection
- **Photo Uploads**: Report and completion photos with MongoDB metadata storage
- **Real-Time Analytics**: Dashboard with charts for building stats, staff workload, recurring faults
- **Push Notifications**: Firebase Cloud Messaging integration (optional)
- **Audit Trail**: Complete history tracking in MySQL + activity logs in MongoDB

### Tech Stack
- **Mobile**: Flutter (Android) with Provider/Riverpod state management
- **Backend**: Python 3.11+, FastAPI, Uvicorn
- **MySQL 8.0**: System of record (3NF schema, triggers, procedures, events, views)
- **MongoDB**: Activity logs, attachments, notifications, NLP results
- **NLP**: scikit-learn (TF-IDF + Logistic Regression), rapidfuzz
- **Authentication**: JWT with bcrypt password hashing
- **Security**: Parameterized queries, input validation, rate limiting, least-privilege DB accounts

---

## 🗄️ Database Design

### ER Model & Normalization
- **ER Diagram**: See `docs/er_diagram.md`
- **3NF Decomposition**: See `docs/normalization.md`
- **Schema**: `sql/schema.sql` with 16 tables in 3NF with full referential integrity (plus 4 MongoDB collections for logs/metadata)

### SQL Features Demonstrated
✅ **DDL**: 16 tables with PKs, FKs, UNIQUEs, CHECKs, ENUMs, ON DELETE rules  
✅ **Triggers**: 6 triggers (status validation, audit trail, asset status sync)  
✅ **Stored Procedures**: 4 procedures with transactions and error handling  
✅ **Events**: MySQL Event Scheduler for automatic escalation (every 30 mins)  
✅ **Views**: 7 views for analytics and reporting  
✅ **Indexes**: 15+ indexes with EXPLAIN analysis  
✅ **Transactions**: ACID compliance with rollback on error  
✅ **Security**: Least-privilege user accounts (`app_user` on localhost only, migration_admin, readonly_user)

---

## 🚀 Quick Start

### ⚡ One-Click Service Startup & Shutdown (Windows PowerShell)

We provide turnkey PowerShell scripts that manage the entire service stack:

```powershell
# 1. Start MongoDB (detached), verify MySQL & Event Scheduler, start FastAPI on 0.0.0.0:8000, and print health check:
.\start_all.ps1

# 2. Stop FastAPI backend and MongoDB cleanly:
.\stop_all.ps1
```

**Key behaviors of `start_all.ps1`**:
- **MongoDB**: If it is not already running, uses a `mongod` Windows service when one exists. Otherwise (or if the service cannot be started) it launches `mongod.exe` as a detached process with `--dbpath "C:\Users\jhenk\mongodb\data"`, which **survives closing the terminal**. That path is specific to the development laptop; on another machine, install MongoDB as a service or edit the paths at the top of the script.
- **MySQL & Event Scheduler**: Validates MySQL connectivity and verifies `event_scheduler = ON` (automatically turns it ON and executes `SET PERSIST event_scheduler = ON` if needed).
- **FastAPI**: Starts backend on `0.0.0.0:8000`, polls `/health`, and prints formatted health JSON confirming `status: healthy`, `mysql: true`, and `mongodb: true`. It also prints the **Phone URL** to enter in the app.

### Reset, Backup and Restore

```powershell
.\reset_demo.ps1                              # Back up, reseed MySQL, clear MongoDB, remove photos, print credentials
.\reset_demo.ps1 -Rebuild                     # Also recreate the database from sql\ (stops the API; restart it after)
.\backup.ps1                                  # Save everything to backups\<timestamp>\
.\restore.ps1 -BackupDir backups\<timestamp>  # Replace current data with that backup (asks for confirmation)
```

- **The seed is fixed**, so every reset gives the same 68 complaints with the same IDs, which the demo script relies on.
- **Backups** contain `mysql.sql` (`mysqldump --routines --triggers --events`), MongoDB data (`mongodump` if installed, otherwise a Python JSON export) and the photos. The `backups\` folder is gitignored because it holds password hashes.
- **What has been tested:** reset, rebuild, and a full backup, reset and restore round trip, with identical table counts, complaint checksums, MongoDB documents and photos afterwards. The `mongod` Windows service branch of `start_all.ps1` and the `mongodump`/`mongorestore` branches have **not** been run, because neither is installed on the development laptop.

### Demo-Day Checklist

**The day before**
- [ ] Run `.\backup.ps1` and copy the newest `backups\` folder to a USB drive.
- [ ] Install the APK on the phone and complete one full complaint on it, end to end.
- [ ] Run the firewall command (see *Running on a Physical Phone*) and open `http://<laptop-ip>:8000/health` in the phone's browser.
- [ ] Find out whether the venue's Wi-Fi lets devices reach each other. If not, or if you are unsure, plan to use a phone hotspot.
- [ ] Practise the script in `docs/viva_prep.md` once, timed.
- [ ] Prepare a fallback: `flutter run -d chrome` from `mobile\` shows the same app in a browser if the phone fails.

**30 minutes before**
- [ ] Plug in the laptop and turn off sleep and Windows Update restarts.
- [ ] Connect the laptop and phone to the same network.
- [ ] Run `.\start_all.ps1`. Confirm `status: healthy`, `mysql: true`, `mongodb: true`, and note the **Phone URL**.
- [ ] Run `.\reset_demo.ps1` for clean, known data.
- [ ] Set the Phone URL in the app (gear icon, then **Test**, then **Save**). The IP changes between networks.
- [ ] Log in once on the phone with each role you will use, then log out.
- [ ] Open a MySQL Workbench or `mysql` window on `campus_complaint_db`, and open `http://localhost:8000/docs` and `docs/er_diagram.png`.

**If something goes wrong during the demo**
| Problem | Fix |
|---|---|
| App shows "Cannot reach the server" | Check the phone's Wi-Fi, reopen the gear icon, and use **Test**. Check `/health` in the phone's browser. |
| API not responding | Run `.\stop_all.ps1`, then `.\start_all.ps1`. |
| Data got messy | Run `.\reset_demo.ps1`. It takes a few seconds and works with the API running. |
| Phone or APK fails | Use `flutter run -d chrome` from `mobile\`. |
| MongoDB down | The core workflow still works. Run `.\start_all.ps1` to bring it back. |
| Everything is broken | Run `.\restore.ps1` for the latest backup, then `.\start_all.ps1`. |

---

### Prerequisites
- Python 3.11+
- MySQL 8.0+
- MongoDB 6.0+
- Flutter SDK 3.0+ (for mobile app)
- Git

### Option 1: One-Click PowerShell (Recommended on Windows)
Simply execute `.\start_all.ps1`. When finished testing, run `.\stop_all.ps1`.

### Option 2: Docker Setup

```bash
# Clone repository
git clone <repo-url>
cd PROJECT

# Copy environment file
cp .env.example .env

# Edit .env with your passwords
nano .env

# Start MySQL and MongoDB
docker-compose up -d

# Wait for databases to be ready (check with docker-compose logs)

# Install Python dependencies
cd backend
pip install -r requirements.txt

# Run database schema and seed
mysql -h localhost -u root -p < ../sql/schema.sql
mysql -h localhost -u root -p < ../sql/triggers.sql
mysql -h localhost -u root -p < ../sql/procedures.sql
mysql -h localhost -u root -p < ../sql/events.sql
mysql -h localhost -u root -p < ../sql/views.sql
mysql -h localhost -u root -p < ../sql/indexes.sql
mysql -h localhost -u root -p < ../sql/security.sql

# Run seed script
cd ../sql
python seed.py

# Train NLP model
cd ../backend
python -m nlp.train

# Start API
python -m app.main
```

API runs at: http://localhost:8000  
API Docs: http://localhost:8000/docs

### Option 2: Local Installation (Windows PowerShell / Linux)

#### 1. MySQL 8.0+ Setup
```powershell
# Start MySQL Service (e.g. MySQL84 or MySQL80 on Windows)
Start-Service MySQL84
# or: net start MySQL84

# Initialize Database Schema & Scripts using root
Get-Content sql\schema.sql | mysql -u root -p campus_complaint_db
Get-Content sql\triggers.sql | mysql -u root -p campus_complaint_db
Get-Content sql\procedures.sql | mysql -u root -p campus_complaint_db
Get-Content sql\events.sql | mysql -u root -p campus_complaint_db
Get-Content sql\views.sql | mysql -u root -p campus_complaint_db
Get-Content sql\indexes.sql | mysql -u root -p campus_complaint_db

# Configure Least-Privilege app_user Account
Get-Content sql\security.sql | mysql -u root -p campus_complaint_db
```

#### 2. Persistent Event Scheduler Setup
To ensure the MySQL Event Scheduler persists across server restarts, execute:
```sql
-- In MySQL shell:
SET PERSIST event_scheduler = ON;
SHOW VARIABLES LIKE 'event_scheduler';  -- Returns ON
SHOW EVENTS FROM campus_complaint_db;   -- Confirms evt_escalation_check is ENABLED
```
*Alternatively, add `event_scheduler=ON` under `[mysqld]` in your MySQL configuration file (`my.ini` on Windows or `/etc/mysql/my.cnf` on Linux).*

#### 3. MongoDB Setup
MongoDB Community Server runs on `localhost:27017`:
```powershell
# If installed as a Windows service:
Start-Service MongoDB
# or start standalone daemon:
mongod --dbpath "C:\Users\<user>\mongodb\data" --bind_ip 127.0.0.1,::1 --port 27017
```

#### 4. Python Backend & Environment Configuration
The backend strictly uses the least-privilege `app_user` for all application queries.
```powershell
# Copy environment configuration
Copy-Item .env.example .env

# Verify .env settings:
# MYSQL_USER=app_user
# MYSQL_PASSWORD=app_password_change_me
# MYSQL_ROOT_PASSWORD=root_password_change_me (used exclusively for migrations/seeding)
# MONGODB_URI=mongodb://localhost:27017

# Create and activate virtual environment
cd backend
python -m venv venv
.\venv\Scripts\Activate.ps1

# Install dependencies
pip install -r requirements.txt

# Run database seed (reads MYSQL_ROOT_PASSWORD to seed users & campus assets)
cd ..
& "backend\venv\Scripts\python.exe" sql\seed.py

# Train NLP Classifier on expanded dataset (415 samples)
& "backend\venv\Scripts\python.exe" backend\nlp\train.py

# Evaluate NLP Classifier & Benchmark
& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py

# Start FastAPI API server
& "backend\venv\Scripts\python.exe" -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

#### Flutter Mobile App Setup & Execution

```powershell
cd mobile

# 1. Fetch Flutter dependencies
flutter pub get

# 2. Static Analysis
flutter analyze

# 3. Run Widget & Unit Tests
flutter test

# 4. Configure Target Backend API URL:
# - On the login screen, tap the settings gear (top right), then Test and Save. It is remembered.
# - Defaults in mobile/lib/config.dart:
#     - Chrome / Web: http://localhost:8000
#     - Android (emulator address): http://10.0.2.2:8000
#     - Physical Phone: set the laptop's Wi-Fi IP with the gear icon (see below)

# 5. Run the Application:
# Launch on Chrome / Web:
flutter run -d chrome

# Launch on Edge:
flutter run -d edge

# Launch on connected Android Device or Emulator:
flutter run -d android
```

#### Android SDK Setup & Building the APK

**Status:** the APK has **not** been built on the development machine, because `flutter doctor` reports `Unable to locate Android SDK`. The Gradle configuration, the Firebase plugins and running on a phone are therefore unverified. The Dart code compiles, the Flutter tests pass, and the app has been run as a web build against the live API.

To build it:

1. Install **Android Studio** from https://developer.android.com/studio. On first launch, choose the *Standard* setup, which installs the Android SDK, Platform Tools and an emulator.
2. In Android Studio, open **More Actions > SDK Manager > SDK Tools**, tick **Android SDK Command-line Tools (latest)**, and click **Apply**.
3. Accept the licences:
   ```powershell
   flutter doctor --android-licenses
   ```
4. Run `flutter doctor -v` and confirm that **Android toolchain** has a tick. If the SDK is in a custom folder, run `flutter config --android-sdk <path>`.
5. Build:
   ```powershell
   cd mobile
   flutter build apk --debug
   ```
   The APK is written to `mobile/build/app/outputs/flutter-apk/app-debug.apk`. The first build downloads Gradle and SDK parts and can take 10 minutes or more.

If the build fails:
- **Java version errors:** the Java on this machine's PATH is Java 8, and Gradle needs 17 or newer. Point Flutter at the JDK that comes with Android Studio:
  ```powershell
  flutter config --jdk-dir "C:\Program Files\Android\Android Studio\jbr"
  ```
- **Path errors:** the project folder has a space in it (`5th SEM`), which some native build tools handle badly. Copy the project to a path with no spaces, such as `C:\campus`, and build there.

#### Running on a Physical Phone (Same Wi-Fi)

1. **Find the laptop's Wi-Fi IP.** `start_all.ps1` prints it, or run `ipconfig` and use the IPv4 address under *Wireless LAN adapter Wi-Fi*. Ignore virtual adapters such as VirtualBox (`192.168.56.x`).
2. **Allow port 8000 through Windows Firewall, once.** Run this in PowerShell **as Administrator**:
   ```powershell
   New-NetFirewallRule -DisplayName "Smart Campus API 8000" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
   ```
   Then set the Wi-Fi network to **Private** in Windows Settings > Network & internet > Wi-Fi > your network. On a network that must stay Public, use `-Profile Any` and remove the rule afterwards.
3. **Check from the phone's browser** that `http://<laptop-ip>:8000/health` shows `"status":"healthy"`. If this fails, the app will fail too, so fix this first.
4. **Install the APK.** Copy `app-debug.apk` to the phone and open it (allow installing from this source), or connect by USB and run `flutter install`.
5. **Set the server in the app.** On the login screen tap the gear icon (top right), enter the laptop's IP (for example `192.168.1.5`; `http://` and port `8000` are added for you), tap **Test**, then **Save**. The setting is remembered.

The API listens on `0.0.0.0:8000`, so it accepts connections from the local network. Campus Wi-Fi often blocks devices from reaching each other (client isolation). If the check in step 3 fails on campus Wi-Fi, use a **phone hotspot** instead: connect the laptop to the hotspot and use the IP it gets there. The IP changes between networks, so set it again in the app.

Removing the firewall rule later:
```powershell
Remove-NetFirewallRule -DisplayName "Smart Campus API 8000"
```

---

## 🔐 Demo Credentials

**All passwords**: `password123`

| Role | Email | Identifier | Access |
|------|-------|------------|--------|
| **Admin** | admin@rvce.edu.in | ADMIN001 | Full system access, user management |
| **Authority (HOD)** | hod.cse@rvce.edu.in | EMP-HOD-001 | View all, escalations, reassign, priority |
| **Maintenance Staff** | ramesh.m@rvce.edu.in | EMP-M-001 | View assigned, update status, photos |
| **Faculty** | priya.sharma@rvce.edu.in | EMP-F-001 | Create complaints, view lab complaints |
| **Student** | rahul.k@rvce.edu.in | 1RV21CS001 | Create complaints, give feedback |

---

## 🧪 Testing & Demonstration

### Manual Escalation (Demo)
```bash
# Trigger escalation check on demand
curl -X POST http://localhost:8000/analytics/run-escalation-check \
  -H "Authorization: Bearer <authority_token>"

# Or via MySQL
mysql -u root -p campus_complaint_db -e "CALL run_escalation_check();"
```

### Demo Query Script
```bash
# Run comprehensive demo queries
mysql -u root -p campus_complaint_db < sql/demo_queries.sql
```

### Run Tests & Verification
Run the complete automated test suite (32 unit/integration tests and live end-to-end integration covering all 5 roles, RBAC 403s, full lifecycle, reopen workflow, and automatic escalation):
```powershell
# 1. Run full pytest suite (32 tests)
& "backend\venv\Scripts\python.exe" -m pytest -v

# 2. Run live End-to-End integration test (against running API)
& "backend\venv\Scripts\python.exe" tests\e2e_live.py

# 3. Run NLP evaluation metrics (held-out split, development benchmark & fresh unbiased hold-out)
& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py
```
*Detailed test outputs and verification results are documented in [`docs/test_report.md`](file:///c:/5th%20SEM/DBMS/PROJECT/docs/test_report.md).*

### Viva Demonstration Script

1. **Show Database Schema**
   ```sql
   SHOW TABLES;
   DESCRIBE complaint;
   SELECT * FROM building;
   ```

2. **Demonstrate 3NF**
   - Walk through `docs/normalization.md`
   - Show functional dependencies
   - Explain decomposition steps

3. **Trigger Demo - Invalid Transition**
   ```sql
   -- Try invalid status transition (registered -> resolved)
   UPDATE complaint SET status = 'resolved' WHERE complaint_id = 1;
   -- Should fail with error
   ```

4. **Procedure Demo - Assignment with Rollback**
   ```sql
   -- Try assigning to non-maintenance user (should rollback)
   CALL assign_complaint(1, <student_user_id>, 1, 'Test');
   -- Verify no changes made
   ```

5. **View Demo**
   ```sql
   SELECT * FROM open_complaints_by_building;
   SELECT * FROM staff_workload;
   SELECT * FROM recurring_faults_per_asset;
   ```

6. **Escalation Demo**
   ```sql
   CALL run_escalation_check();
   SELECT * FROM escalation_log ORDER BY escalated_at DESC LIMIT 5;
   ```

7. **Analytics via API**
   - Open http://localhost:8000/docs
   - Login as authority
   - Test `/analytics/stats`, `/analytics/buildings`, `/analytics/staff-workload`

8. **Mobile App Demo**
   - Login as student → Create complaint with photo
   - Login as admin → Assign to staff
   - Login as staff → Update status → Upload completion photo
   - Login as student → Give feedback → Accept/Reject

---

## 📁 Project Structure

```
PROJECT/
├── start_all.ps1                # One-click startup (MongoDB, MySQL check, venv, FastAPI)
├── stop_all.ps1                 # One-click shutdown for backend services
├── backend/
│   ├── app/
│   │   ├── main.py              # FastAPI application & lifecycle
│   │   ├── config.py            # Settings management (.env loader)
│   │   ├── db.py                # Database connections (MySQL pool + PyMongo)
│   │   ├── security.py          # Auth & security utilities (JWT, bcrypt)
│   │   ├── deps.py              # Dependency injection & RBAC checkers
│   │   ├── schemas.py           # Pydantic request/response schemas
│   │   └── routers/
│   │       ├── auth.py          # Authentication & token endpoints
│   │       ├── campus.py        # Buildings, floors, rooms, assets
│   │       ├── complaints.py    # Complaint CRUD, assignment, status, feedback
│   │       ├── analytics.py     # Views & performance reports
│   │       ├── nlp.py           # NLP suggestion & health endpoints
│   │       ├── notifications.py # Real-time notification endpoints
│   │       └── admin.py         # User, room, and asset management
│   ├── nlp/
│   │   ├── train.py             # NLP model training pipeline
│   │   ├── predict.py           # TF-IDF + LogisticRegression + RapidFuzz
│   │   ├── expand_dataset.py    # Training dataset generation (415 samples)
│   │   └── evaluate.py          # Evaluation script (held-out & benchmarks)
│   ├── uploads/                 # Photo storage
│   └── requirements.txt
├── sql/
│   ├── schema.sql               # DDL with 16 3NF tables
│   ├── triggers.sql             # 6 triggers
│   ├── procedures.sql           # 4 stored procedures
│   ├── events.sql               # Escalation event (runs every 30 minutes)
│   ├── views.sql                # 7 analytics views
│   ├── indexes.sql              # Performance indexes
│   ├── security.sql             # Least-privilege grants (app_user on localhost)
│   ├── seed.py                  # Idempotent seed script
│   └── demo_queries.sql         # Viva demonstration queries
├── mobile/                      # Flutter mobile application
├── data/
│   └── complaints_labelled.csv  # Script-generated training data (415 balanced samples)
├── docs/
│   ├── er_diagram.md            # ER diagram with Mermaid
│   ├── normalization.md         # 1NF → 2NF → 3NF decomposition
│   ├── architecture.md          # System architecture
│   ├── lifecycle.md             # Complaint state diagram
│   └── test_report.md           # Comprehensive test results
├── tests/
│   ├── test_api.py              # 14 FastAPI integration & security tests
│   ├── test_database.py         # 10 SQL procedure, trigger, & grant tests
│   ├── test_nlp.py              # 8 NLP classifier & fuzzy matching tests
│   ├── e2e_live.py              # Live end-to-end integration test
│   ├── nlp_samples.csv          # 30 development benchmark samples
│   └── nlp_holdout.csv          # 30 fresh unbiased hold-out complaints
├── docker-compose.yml           # MySQL + MongoDB containers
├── .env.example                 # Environment template with placeholders
└── README.md                    # Project documentation
```

---

## 🔒 Security Features

1. **Authentication**: JWT tokens with bcrypt password hashing
2. **Authorization**: Role-based access control on every endpoint
3. **SQL Injection Prevention**: Parameterized queries only, no f-strings
4. **Input Validation**: Pydantic schemas with field validators
5. **File Upload Security**: Type/size validation, MIME checking, random filenames
6. **Database Security**: Least-privilege accounts (app_user has minimal GRANTs)
7. **Rate Limiting**: Login endpoint rate-limited to 5/minute
8. **Audit Trail**: All actions logged in audit_log + MongoDB activity_logs

---

## 📊 Analytics & Reporting

### Available Reports
- Complaint statistics by status, priority, category
- Open complaints per building with priority breakdown
- Average resolution time by building and category
- Staff workload (active, resolved, closed complaints per staff)
- Recurring faults (assets with 3+ complaints)
- Escalated complaints list
- Feedback ratings analysis

### Access
- **API**: `/analytics/*` endpoints (admin/authority only)
- **Mobile**: Dashboard screen with fl_chart visualizations

---

## 🤖 NLP Extension

### Features
1. **Category Classification**: TF-IDF + Logistic Regression (6 categories)
2. **Priority Suggestion**: TF-IDF + Logistic Regression, plus safety rules that can only raise a result to high
3. **Room/Asset Detection**: Fuzzy string matching with rapidfuzz

These are suggestions: the user reviews them before submitting. Set `NLP_ENABLED=false` in `.env` to switch them off; complaints can still be filed by hand.

### Honest accuracy (full detail in `docs/test_report.md`)
| Metric | Fresh hold-out (`tests/nlp_holdout.csv`, 30 rows) |
|---|---:|
| Category | 93.3% (28/30) |
| Priority | **63.3% (19/30), the same as before the classifier was added** |
| Room | 100.0% (30/30) |
| Asset | 93.3% (28/30) |

The priority classifier scored 80.0% on a held-out split of its own training file (the keyword rules scored 41.7% there), but did not raise the overall hold-out score. It catches more high and medium complaints and rates many low ones too high. All training data is synthetic.

### Training
```powershell
& "backend\venv\Scripts\python.exe" backend\nlp\train.py
```
This trains both models from `data/complaints_labelled.csv` (415 rows) and `data/priority_labelled.csv` (297 rows).

### Evaluation
```powershell
& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py
```

### Usage
- **API**: `POST /nlp/suggest` with complaint text; `GET /nlp/health` shows which models are loaded
- **Mobile**: "Suggest" button on the complaint form

---

## 🔔 Notifications

### How it works
Every notification goes through `notify()` in `backend/app/services/notifier.py`:

1. It is written to MongoDB `notification_log`, which is what the app's Notifications screen shows.
2. A push is attempted through the active `Notifier`:
   - **`FirebaseNotifier`**: real FCM push. Used only when `FIREBASE_CREDENTIALS_PATH` is set in `.env`.
   - **`LogNotifier`** (default): no push is sent. The in-app list is the only channel.

Pushes run after the database commit, on a background thread, and all errors are caught, so a Firebase failure can never affect a complaint. Each log entry records its `delivery` state (`sent`, `failed`, `no_device`, `in_app_only`). `GET /health` shows which channel is active in its `push` field. Tokens that FCM reports as dead are deleted from `device_token`.

| Event | Who is notified |
|---|---|
| Complaint assigned | Staff member and reporter |
| Status changed | Reporter and assigned staff |
| Feedback given | Assigned staff |
| Complaint escalated | The authority it was escalated to |

Escalations are created inside MySQL by `evt_escalation_check`, which cannot call FCM. The API therefore checks `escalation_log` every 60 seconds (`ESCALATION_POLL_SECONDS`) and notifies each new escalation exactly once.

The Flutter app registers its token with `POST /auth/device-token` after login and removes it with `DELETE /auth/device-token` on logout (`mobile/lib/services/push_service.dart`).

### Turning on real FCM
**Status:** tested only with a mocked Firebase client (`tests/test_notifications.py`). No push has been delivered to a real phone yet, because that needs a Firebase project, which only your team can create. Without these steps the system works fully, with in-app notifications only.

1. Create a project at https://console.firebase.google.com (Analytics is not needed).
2. **Android app config:** in Project settings, choose *Add app* > Android, and enter the package name `com.rvce.campus.mobile`. Download `google-services.json` and put it at `mobile/android/app/google-services.json`. The Gradle build applies the Google Services plugin automatically when this file exists.
3. **Server key:** in Project settings > *Service accounts*, click *Generate new private key*. Save the file as `firebase_credentials.json` in the project root (it is gitignored, so never commit it).
4. Add this line to `.env`:
   ```
   FIREBASE_CREDENTIALS_PATH=C:/5th SEM/DBMS/PROJECT/firebase_credentials.json
   ```
5. Restart the API and check that `http://localhost:8000/health` shows `"push": "firebase"`. If it still shows `"log"`, see `backend/app.log` for the reason.
6. Rebuild and install the app (`flutter build apk --debug`), log in, and allow notifications when asked.
7. Test it: log in as staff on the phone and put the app in the background. On another device, or in Swagger, assign a complaint to that staff member as the authority. The phone should show a notification within a few seconds.

Both JSON files are secrets. They are listed in `.gitignore`, so check `git status` before committing.

---

## 🐛 Troubleshooting

### MySQL Event Scheduler Not Running
```sql
SET GLOBAL event_scheduler = ON;
SHOW VARIABLES LIKE 'event_scheduler';
```

### MongoDB Connection Failed
- Check if MongoDB is running: `systemctl status mongod`
- API continues working without MongoDB (logs warnings)

### Flutter Build Issues
```bash
flutter clean
flutter pub get
flutter build apk
```

### API CORS Errors
- Add your frontend URL to `CORS_ORIGINS` in .env
- For mobile: Add emulator IP (10.0.2.2) and device IP

---

## 📝 Assumptions

1. **Campus Structure**: 3 buildings (Lab, Classroom, Staff Room) with realistic room/asset counts
2. **Escalation Policy**: High=48h, Medium=96h, Low=168h (configurable in escalation_policy table)
3. **Photo Storage**: Local filesystem (uploads/ directory); production should use cloud storage
4. **NLP Training Data**: Synthetic but realistic (200+ examples); real data will improve accuracy
5. **Roles**: Fixed 5 roles; extensible by adding to role table
6. **FCM**: Optional; system works fully without Firebase

---

## 👥 Team

**Course**: CD252IA - Database Management Systems  
**Institution**: RV College of Engineering  
**Department**: Computer Science and Engineering

---

## 📄 License

This project is for academic purposes only.

---

## 🙏 Acknowledgments

- RV College of Engineering, CSE Department
- Faculty supervisors for guidance
- Open-source community (FastAPI, Flutter, scikit-learn)

---

**For questions or issues, refer to project documentation in `docs/` or contact the team.**
