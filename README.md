# Smart Campus Resource & Complaint Management System

**CD252IA - Database Management Systems Course Project**  
**RV College of Engineering - CSE Department**

A mobile-first complaint management system for campus facilities with a database-centred design: MySQL in 3NF with triggers, procedures and a scheduled event, MongoDB for logs and metadata, and NLP suggestions.

## Project reports and diagrams

| Material | Files |
|---|---|
| Final report | [PDF](report/DBMS_Project_Report_Smart_Campus.pdf) · [Submission PDF](report/409,411.pdf) · [Word](report/DBMS_Project_Report_Smart_Campus.docx) · [Word without page breaks](report/DBMS_Project_Report_Smart_Campus_NoBreaks.docx) |
| Synopsis | [Updated synopsis](report/Synopsis_Updated.docx) · [Synopsis PDF](report/SYn/409,411.pdf) · [Earlier proposal](Synopsis_Revised.docx) |
| Presentation | [PowerPoint slides](report/409,411.pptx) |
| Design | [Architecture](report/figures/fig1_architecture.png) · [Methodology](report/figures/fig2_methodology.png) · [ER diagram](report/figures/fig3_er.png) |
| Level 2 data flow diagrams | [Complaint registration](report/figures/dfd_level2_register.png) · [Staff assignment](report/figures/dfd_level2_assign.png) |

For a walkthrough, open the [viva guide](docs/viva_prep.md) and [watch the database changes](#live-database-demo) alongside the app.

## Recorded test results (November 7, 2026)

| Passing | Not yet verified |
|---|---|
| 133 backend and database tests | Full complaint workflow on a physical phone |
| Live end-to-end suite against the running API | **Real push notifications**: needs a Firebase project (see *Turning on real FCM*) |
| `flutter analyze` and 47 Flutter tests | `mongod` service and `mongodump` script branches; Docker option |
| Debug APK built and driven on an Android emulator (API 37) | Full setup from a fresh clone on another machine |

**NLP priority accuracy on the independent hold-out is 63.3%**, and adding a classifier did not raise it. Full results: [`docs/test_report.md`](docs/test_report.md).

---

## 📋 Project Overview

### Features
- **Android app**: The Smart Campus launcher icon identifies the app. On narrow screens, the Recurring Faults heading wraps to fit the analytics dashboard. The [screen test](mobile/test/narrow_screens_test.dart) scrolls down to check this card.
- **Role-Based Access Control**: Student, Faculty, Maintenance Staff, Authority (HOD), Admin
- **Complete Complaint Lifecycle**: Register → Assign → In Progress → Resolved → Feedback → Closed/Reopened
- **Automatic Escalation**: MySQL Event Scheduler escalates overdue complaints to authority
- **NLP Suggestions**: AI-powered category, priority, room, and asset detection
- **Photo Uploads**: Report and completion photos with MongoDB metadata storage
- **Analytics Dashboard**: Complaints per building and room, average resolution time, staff workload, recurring faults per asset, escalation count
- **Notifications**: In-app list, plus Firebase Cloud Messaging push once a Firebase project is configured
- **Audit Trail**: Complete history tracking in MySQL + activity logs in MongoDB

### Tech Stack
- **Mobile**: Flutter (Android) with Provider state management
- **Backend**: Python 3.11+, FastAPI, Uvicorn
- **MySQL 8.0**: System of record (3NF schema, triggers, procedures, events, views)
- **MongoDB**: Activity logs, attachments, notifications, NLP results
- **NLP**: scikit-learn (word and character TF-IDF, calibrated linear SVM, Logistic Regression), RapidFuzz
- **Authentication**: JWT with bcrypt password hashing
- **Security**: Parameterized queries, input validation, failed-login rate limiting, least-privilege DB accounts

---

## 🗄️ Database Design

### ER Model & Normalization
- **ER Diagram**: [Rendered diagram](report/figures/fig3_er.png) · [Mermaid source and relationships](docs/er_diagram.md)
- **3NF Decomposition**: See `docs/normalization.md`
- **Schema**: `sql/schema.sql` with 16 tables in 3NF with full referential integrity (plus 4 MongoDB collections for logs/metadata)

### SQL Features Demonstrated
✅ **DDL**: 16 tables with PKs, FKs, UNIQUEs, CHECKs, ENUMs, ON DELETE rules  
✅ **Triggers**: 6 triggers (status validation, audit trail, asset status sync)  
✅ **Stored Procedures**: 5 procedures with transactions and error handling  
✅ **Events**: MySQL Event Scheduler for automatic escalation (every 30 mins)  
✅ **Views**: 8 views for analytics and reporting  
✅ **Indexes**: 27 named indexes with EXPLAIN analysis  
✅ **Transactions**: ACID compliance with rollback on error  
✅ **Security**: Least-privilege accounts: `app_user` (localhost only, no direct UPDATE on complaints), migration_admin, readonly_user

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

- **The seed is fixed**, so every reset gives the same 64 complaints with the same IDs, which the demo script relies on. Changing the rooms or assets in the seed can change those complaints, so re-check the IDs in `docs/viva_prep.md` afterwards.
- **Campus layout** (every floor also has a washroom and a staircase; the Laboratory and Staff Room buildings have a lift):
  - **Classroom Building**, 5 floors: Classroom 001 to 004 on the ground floor, 101 to 104 on the 1st, and so on up to 401 to 404 on the 4th.
  - **Laboratory Building**, 3 floors, from the college's lab table: Lab 1 to Lab 4 on the ground floor, Lab 5 to Lab 10 on the 1st, and Lab 11 to Lab 14 plus PG Lab 15 and PG Lab 16 on the 2nd. Labs are named by number, as the table gives no subjects.
  - **Staff Room Building**, 4 floors: HOD Office and Office Room (room type `office`) on the ground floor, and one Staff Room on each of the 1st, 2nd and 3rd floors.
- **Seeded dates are relative to the reset.** Resolved and closed complaints are historical. Open complaints are created 1 to 6 hours before the reset, except #60, #61 and #62, which are high priority and 72 hours old so that escalation has something to show. The next check escalates those three to level 1. MySQL compares completed hours using a strict greater-than test. High-priority complaints qualify at 49 hours for level 1 and 97 hours for level 2. The three seeded cases therefore qualify for level 2 about 25 hours after reset.
- **Backups** contain `mysql.sql` (`mysqldump --routines --triggers --events`), MongoDB data (`mongodump` if installed, otherwise a Python JSON export) and the photos. The `backups\` folder is gitignored because it holds password hashes.
- **What has been tested:** reset, rebuild, and a full backup, reset and restore round trip, with identical table counts, complaint checksums, MongoDB documents and photos afterwards. The `mongod` Windows service branch of `start_all.ps1` and the `mongodump`/`mongorestore` branches have **not** been run, because neither is installed on the development laptop.

### Demo-Day Checklist

See the [mobile setup guide](mobile/README.md), [system architecture](docs/architecture.md) and [complaint lifecycle](docs/lifecycle.md).

**The day before**
- [ ] Run `.\backup.ps1` and copy the newest `backups\` folder to a USB drive.
- [ ] Install the APK on the phone and complete one full complaint on it, end to end.
- [ ] Follow *Running on a Physical Phone* and open `http://<laptop-ip>:8000/health` in the phone's browser.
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
- [ ] Open the [ER diagram](report/figures/fig3_er.png) and [local API docs](http://localhost:8000/docs). Run `.\watch_db.ps1` in a second PowerShell window to follow the MySQL changes.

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

### From a Fresh Clone (Windows)

Clone the repository in PowerShell and run the setup commands from its root.

```powershell
git clone https://github.com/Jhenkar-HN/Smart-Complaint-Management-System.git
Set-Location Smart-Complaint-Management-System
```

Use a fresh demo database for this setup. The rebuild step replaces the project database, clears the MongoDB demo collections and removes uploaded photos. On an existing installation, use `.\start_all.ps1` to resume work.

1. Install MySQL 8 and MongoDB, and make sure both are running (details in *Option 2* below).
2. Create the settings file, then edit `.env` to set `MYSQL_ROOT_PASSWORD` and a real `SECRET_KEY`:
   ```powershell
   Copy-Item .env.example .env
   ```
3. Create the Python environment:
   ```powershell
   python -m venv backend\venv
   backend\venv\Scripts\python.exe -m pip install -r backend\requirements.txt
   ```
4. Create and seed the database, and train the NLP models (the model files are not in git):
   ```powershell
   .\reset_demo.ps1 -Rebuild -SkipBackup
   backend\venv\Scripts\python.exe backend\nlp\train.py
   ```
5. Start everything. `start_all.ps1` has paths for the development laptop's MongoDB at the top of the script; edit those if MongoDB is not installed as a service.
   ```powershell
   .\start_all.ps1
   ```

These steps follow the scripts, and `-Rebuild` has been run on the development laptop, but the whole sequence has not been run from a new clone on another machine.

### Option 1: One-Click PowerShell (Recommended on Windows)
Simply execute `.\start_all.ps1`. When finished testing, run `.\stop_all.ps1`.

### Option 3: Docker Setup (not tested)

**This option has not been run.** `sql/security.sql` restricts `app_user` to `localhost`, so an API running outside the container would be refused until that account's host is changed. Use Option 2 for the demo.

```bash
# Clone repository
git clone https://github.com/Jhenkar-HN/Smart-Complaint-Management-System.git
cd Smart-Complaint-Management-System

# Copy environment file
cp .env.example .env

# Edit .env: set your passwords and a real SECRET_KEY (the API will not start without one)
nano .env

# Start MySQL and MongoDB
docker-compose up -d

# Wait for databases to be ready (check with docker-compose logs)

# Install Python dependencies
cd backend
pip install -r requirements.txt

# Run database schema and seed (schema.sql creates the database)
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

### Option 2: Local Installation (Windows PowerShell)

#### 1. MySQL 8.0+ Setup
```powershell
# Start MySQL Service (e.g. MySQL84 or MySQL80 on Windows)
Start-Service MySQL84
# or: net start MySQL84
```
The database itself is created in step 4, after `.env` is set up.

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

# Edit .env:
# MYSQL_ROOT_PASSWORD=<your MySQL root password> (used only for setup and seeding)
# SECRET_KEY=<random string> (required, the API will not start without it). Generate one with:
#   python -c "import secrets; print(secrets.token_urlsafe(48))"
# MYSQL_USER and MYSQL_PASSWORD are already correct for sql\security.sql

# Create and activate virtual environment
cd backend
python -m venv venv
.\venv\Scripts\Activate.ps1

# Install dependencies
pip install -r requirements.txt

# Fresh demo setup only. Rebuild replaces existing data and skips backup.
cd ..
.\reset_demo.ps1 -Rebuild -SkipBackup

# Train both NLP models (the model files are not in git)
& "backend\venv\Scripts\python.exe" backend\nlp\train.py

# Evaluate NLP Classifier & Benchmark
& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py

# Start everything (or run uvicorn yourself from the backend folder)
.\start_all.ps1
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

**Status:** the debug APK builds on the development machine (about 155 MB) and has been driven through the main flows on an Android emulator (API 37). See section 9 of `docs/test_report.md`. The recorded end-to-end device run used the emulator. A later phone layout issue led to the [Recurring Faults regression test](mobile/test/narrow_screens_test.dart).

To build it on another machine:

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
2. **Allow port 8000 through Windows Firewall, if needed.** Windows may already allow it: on the development laptop an allow rule for this Python build covers Private and Public networks, but that rule stops matching when Python updates. If the check in step 3 fails, run this script once. It asks for Administrator rights:
   ```powershell
   .\firewall_open_8000.ps1
   ```
   Its rule covers **Private** networks only, so also set the Wi-Fi network to **Private** in Windows Settings > Network & internet > Wi-Fi > your network. The script warns you if a network is marked Public.
3. **Check from the phone's browser** that `http://<laptop-ip>:8000/health` shows `"status":"healthy"`. If this fails, the app will fail too, so fix this first.
4. **Install the APK.** Copy `app-debug.apk` to the phone and open it (allow installing from this source), or connect by USB and run `flutter install`.
5. **Set the server in the app.** On the login screen tap the gear icon (top right), enter the laptop's IP (for example `192.168.1.5`; `http://` and port `8000` are added for you), tap **Test**, then **Save**. The setting is remembered.

The API listens on `0.0.0.0:8000`, so it accepts connections from the local network. Campus Wi-Fi often blocks devices from reaching each other (client isolation). If the check in step 3 fails on campus Wi-Fi, use a **phone hotspot** instead: connect the laptop to the hotspot and use the IP it gets there. The IP changes between networks, so set it again in the app.

Removing the firewall rule later:
```powershell
.\firewall_open_8000.ps1 -Remove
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

### Live database demo

Start the services, then open PowerShell at the repository root. Run the [MySQL monitor](watch_db.ps1) while registering a complaint, assigning staff and updating its status in the app.

```powershell
.\watch_db.ps1
```

The monitor shows the six newest rows from each of `complaint`, `status_history` and `assignment` every three seconds. Follow the same complaint ID across the three tables to see when the assignment procedure adds a row and when triggers record status changes. Press **Ctrl+C** to stop. For ten rows every five seconds, use `.\watch_db.ps1 -Seconds 5 -Rows 10`.

In another PowerShell window, run the [MongoDB helper](scripts/mongo_tools.py) from the same directory. Replace `65` with the complaint ID shown in MySQL.

```powershell
# Count documents in each collection
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py count

# Show counts and up to two recent documents per collection
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py show

# Filter the snapshot by ID
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py show 65
```

The helper checks activity logs, attachment metadata, notifications and NLP results. It matches `entity_id` for activity logs and `complaint_id` for the other collections. Run it again after each action to see the updated snapshot.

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
Run the automated tests (135 unit and integration tests, plus a live end-to-end suite covering all 5 roles, access control, the full lifecycle, reopening and escalation). They need the seeded database, so run `.\reset_demo.ps1` first if the data has changed:
```powershell
# 1. Run full pytest suite
& "backend\venv\Scripts\python.exe" -m pytest -v

# 2. Run live End-to-End integration test (against running API)
& "backend\venv\Scripts\python.exe" tests\e2e_live.py

# 3. Run NLP evaluation metrics (held-out split, development benchmark & fresh unbiased hold-out)
& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py
```
*Detailed results, including what could not be verified, are in [`docs/test_report.md`](docs/test_report.md).*

### Viva Demonstration Script

See [`docs/viva_prep.md`](docs/viva_prep.md): a timed 10-minute demo with exact clicks and SQL, 40 likely questions with model answers, and a list of things not to claim.

---

## 📁 Project Structure

```
Smart-Complaint-Management-System/
├── report/                      # Reports, synopsis and presentation slides
│   └── figures/                 # Architecture, methodology, ER and Level 2 DFDs
├── RESUME_PROJECT_DETAILS.md    # Technical project summary
├── watch_db.ps1                 # Live MySQL complaint, history and assignment view
├── start_all.ps1                # One-click startup (MongoDB, MySQL check, venv, FastAPI)
├── stop_all.ps1                 # One-click shutdown for backend services
├── reset_demo.ps1               # Back up, reseed MySQL, clear MongoDB, print credentials
├── backup.ps1 / restore.ps1     # Timestamped backup of MySQL, MongoDB and photos, and restore
├── scripts/
│   ├── common.ps1               # Shared PowerShell setup and database helpers
│   └── mongo_tools.py           # MongoDB inspection, export, import and reset
├── backend/
│   ├── app/
│   │   ├── main.py              # FastAPI application & lifecycle
│   │   ├── config.py            # Settings management (.env loader)
│   │   ├── db.py                # Database connections (MySQL pool + PyMongo)
│   │   ├── security.py          # Auth & security utilities (JWT, bcrypt)
│   │   ├── deps.py              # Dependency injection & RBAC checkers
│   │   ├── schemas.py           # Pydantic request/response schemas
│   │   ├── services/
│   │   │   ├── notifier.py      # Notifier, FirebaseNotifier, LogNotifier, escalation polling
│   │   │   └── mongo_logging.py # MongoDB activity, notification and NLP logs
│   │   └── routers/
│   │       ├── auth.py          # Authentication & token endpoints
│   │       ├── campus.py        # Buildings, floors, rooms, assets
│   │       ├── complaints.py    # Complaint CRUD, assignment, status, feedback
│   │       ├── analytics.py     # Views & performance reports
│   │       ├── nlp.py           # NLP suggestion & health endpoints
│   │       ├── notifications.py # In-app notification endpoints
│   │       ├── files.py         # Authorized photo downloads
│   │       └── admin.py         # User, room, and asset management
│   ├── nlp/
│   │   ├── train.py             # Trains the category and priority models
│   │   ├── train_priority.py    # Priority classifier training
│   │   ├── category.py          # Category preprocessing, cross-validation and model storage
│   │   ├── predict.py           # Category and priority suggestions, safety rules, RapidFuzz
│   │   ├── expand_dataset.py    # Training dataset generation (415 samples)
│   │   └── evaluate.py          # Evaluation script (held-out & benchmarks)
│   ├── uploads/                 # Photo storage
│   └── requirements.txt
├── sql/
│   ├── schema.sql               # DDL with 16 3NF tables
│   ├── triggers.sql             # 6 triggers
│   ├── procedures.sql           # 5 stored procedures
│   ├── events.sql               # Escalation event (runs every 30 minutes)
│   ├── views.sql                # 8 analytics views
│   ├── indexes.sql              # Performance indexes
│   ├── security.sql             # Least-privilege grants (app_user on localhost)
│   ├── seed.py                  # Idempotent seed script
│   └── demo_queries.sql         # Viva demonstration queries
├── mobile/                      # Flutter mobile application
├── data/
│   ├── complaints_labelled.csv  # Original category dataset (415 rows)
│   ├── category_supplement.csv  # 76 additional synthetic training examples
│   └── priority_labelled.csv    # Priority training data (297 rows, synthetic)
├── docs/
│   ├── er_diagram.md            # ER diagram with Mermaid
│   ├── normalization.md         # 1NF → 2NF → 3NF decomposition
│   ├── architecture.md          # System architecture
│   ├── lifecycle.md             # Complaint state diagram
│   ├── test_report.md           # Test results, audit findings, what is unverified
│   └── viva_prep.md             # Demo script, viva questions, things not to claim
├── tests/
│   ├── test_api.py              # 15 FastAPI integration & security tests
│   ├── test_audit_fixes.py      # 46 regression tests for audit findings
│   ├── test_database.py         # 30 SQL procedure, trigger, & grant tests
│   ├── test_nlp.py              # 25 NLP classifier & fuzzy matching tests
│   ├── test_notifications.py    # 19 push tests with a mocked Firebase client
│   ├── e2e_live.py              # Live end-to-end integration test
│   ├── nlp_samples.csv          # 30 development benchmark samples
│   └── nlp_holdout.csv          # 30 separate benchmark complaints
├── docker-compose.yml           # MySQL + MongoDB containers
├── .env.example                 # Environment template with placeholders
└── README.md                    # Project documentation
```

---

## 🔒 Security Features

1. **Authentication**: JWT tokens with bcrypt password hashing. The API refuses to start without a real `SECRET_KEY`.
2. **Authorization**: Role checks plus per-complaint ownership checks. The role is read from MySQL on each request, and self-registration is limited to student and faculty.
3. **SQL Injection Prevention**: Parameterized queries for all values. The only f-string SQL is in `seed.py`, using a fixed list of table names.
4. **Input Validation**: Pydantic schemas
5. **File Upload Security**: Extension, magic-byte and size checks, random filenames, and photos served only to users who can see the complaint
6. **Database Security**: `app_user` cannot update complaints directly. Only DEFINER stored procedures can, so the rules cannot be skipped.
7. **Rate Limiting**: 5 failed logins per minute per client and email (in memory, resets on restart)
8. **Audit Trail**: `status_history` (written by triggers, never edited), `audit_log`, and key actions in MongoDB `activity_logs`

**Limits:** this demo runs over plain HTTP, so tokens are not encrypted in transit. Self-registration has no email verification. `security.sql` holds a default password for `app_user`. Production would need HTTPS and changed credentials.

---

## 📊 Analytics & Reporting

### Available Reports
- Complaint statistics by status, with escalation count
- Complaints per building and per room
- Average resolution time by building (the category view exists in SQL)
- Staff workload (active, resolved, closed complaints per staff)
- Recurring faults (assets with 3+ complaints)
- Escalated complaints list

### Access
- **API**: `/analytics/*` endpoints (admin/authority only)
- **Mobile**: Dashboard screen with fl_chart visualizations

---

## 🤖 NLP Extension

### Features
1. **Category Classification**: Word and character TF-IDF with a calibrated linear SVM (6 categories)
2. **Priority Suggestion**: TF-IDF + Logistic Regression, plus safety rules that can only raise a result to high
3. **Room/Asset Detection**: Fuzzy string matching with rapidfuzz

For category prediction, the pipeline removes numbered room and floor references and keeps negations such as “not” and “without”. Room, asset and priority detection receive the original text. Below 60% category confidence, Flutter asks the reporter to confirm the suggestion or choose a category. A missing prediction requires manual selection. Higher-confidence suggestions remain editable. Set `NLP_ENABLED=false` in `.env` to switch them off; complaints can still be filed by hand.

### Honest accuracy (full detail in `docs/test_report.md`)
| Metric | Separate hold-out (`tests/nlp_holdout.csv`, 30 rows) |
|---|---:|
| Category | 93.3% (28/30) |
| Priority | **63.3% (19/30), the same as before the classifier was added** |
| Room | 66.7% (20/30) |
| Asset | 93.3% (28/30) |

The priority classifier scored 80.0% on a held-out split of its own training file (the keyword rules scored 41.7% there), but did not raise the overall hold-out score. It catches more high and medium complaints and rates many low ones too high. All training data is synthetic.

### Training
```powershell
& "backend\venv\Scripts\python.exe" backend\nlp\train.py
```
The category trainer holds out the original 83 test rows before adding [76 synthetic examples](data/category_supplement.csv) to the 332 training rows. Five-fold cross-validation on the 408 training rows selects the highest mean macro F1 among Logistic Regression, Complement Naive Bayes and a calibrated linear SVM. The selected pipeline scored 76/83 (91.57%) on the original split, up from 69/83. Both versions scored 28/30 on the separate benchmark.

Training writes the selected features and classifier together to `backend/nlp/models/category.pkl`. Restart the API after training to reload the pipeline. Older installations can load the previous two-file model until retraining. Priority uses its own 297 labelled examples.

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
- Run `.\start_all.ps1`, which starts it if needed
- The core workflow keeps working without MongoDB, but in-app notifications cannot be listed until it returns

### Flutter Build Issues
```bash
flutter clean
flutter pub get
flutter build apk
```

### API CORS Errors
- Browser builds only: add your frontend URL to `CORS_ORIGINS` in .env (localhost on any port is already allowed)
- The Android app does not use CORS

---

## 📝 Assumptions

1. **Campus Structure**: 3 buildings (Lab, Classroom, Staff Room) with realistic room/asset counts
2. **Escalation Policy**: High=48h, Medium=96h, Low=168h (configurable in escalation_policy table)
3. **Photo Storage**: Local filesystem (uploads/ directory); production should use cloud storage
4. **NLP Training Data**: All synthetic (491 category rows including the supplement, 297 priority rows); real data would be the biggest improvement
5. **Roles**: Fixed 5 roles; extensible by adding to role table
6. **FCM**: Optional; without Firebase, notifications appear in the app's list only
7. **Department Authority**: There is no department table. Each building names the authority who receives its escalations (`building.authority_id`), and the seed has one HOD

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
