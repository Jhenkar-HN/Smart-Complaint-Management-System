# Smart Campus Resource & Complaint Management System

Use PowerShell on Windows. For the configured laptop, start with the two terminals below. On a new computer, follow [First-time setup](#first-time-setup).

## Daily startup

### Terminal 1 — Start the backend

```powershell
Set-Location 'C:\5th SEM\DBMS\PROJECT'
.\start_all.ps1
```

The [startup script](start_all.ps1) starts MongoDB if needed, checks MySQL and its event scheduler, then starts FastAPI on port 8000. MySQL must already be running. If the MySQL check fails on this laptop, open PowerShell as administrator and run `Start-Service MySQL84`, then retry the startup script.

Open the [health check](http://localhost:8000/health). Look for `"status": "healthy"`, `"mysql": true` and `"mongodb": true`. The [Swagger UI](http://localhost:8000/docs) lists the API operations.

### Terminal 2 — Run the Flutter app

```powershell
Set-Location 'C:\5th SEM\DBMS\PROJECT\mobile'
flutter pub get
flutter run -d chrome
```

Run `flutter pub get` on first use and after dependency changes. For everyday use, you can go straight to `flutter run -d chrome`.

### Android emulator or phone

Start an emulator in Android Studio, or enable USB debugging on a phone and connect it by USB. From the `mobile` directory, run:

```powershell
flutter devices
flutter run
```

Choose the Android device when prompted. For a physical phone, connect both devices to the same Wi-Fi network. On the login screen, tap the gear, enter the **Phone URL** printed by the startup script, then tap **Test** and **Save**. A saved address overrides the default after restarting the app.

| Client | Backend address |
|---|---|
| Chrome on the laptop | `http://localhost:8000` |
| Android emulator | `http://10.0.2.2:8000` |
| Physical phone | `http://<laptop-Wi-Fi-IP>:8000` |

If the phone cannot connect, open the Phone URL with `/health` appended in its browser. Check the laptop's Wi-Fi address with `ipconfig` and follow the [phone networking instructions](README.md#running-on-a-physical-phone-same-wi-fi).

## Demo accounts

All seeded accounts use the password `password123`.

| Role | Email |
|---|---|
| Student | rahul.k@rvce.edu.in |
| Faculty | priya.sharma@rvce.edu.in |
| Authority (HOD) | hod.cse@rvce.edu.in |
| Maintenance staff | ramesh.m@rvce.edu.in |
| Administrator | admin@rvce.edu.in |

Try submitting a complaint as a student. Assign it as the HOD, start and resolve it as maintenance staff, then sign back in as the student to accept or reopen it.

## Monitor database changes

Open another PowerShell window in the project root, the directory containing `start_all.ps1`.

```powershell
.\watch_db.ps1
```

The monitor refreshes the MySQL complaint, status history and assignment tables every three seconds. Press **Ctrl+C** to stop it.

For MongoDB, run these commands from the project root. Replace `65` with your complaint ID.

```powershell
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py show
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py show 65
```

The first command shows recent documents across all four collections. The second filters by ID. Run the commands again to refresh the snapshot. See the [viva guide](docs/viva_prep.md) for the full demo.

## Stop the project

Press **Ctrl+C** in the Flutter and monitoring terminals. From the project root, run:

```powershell
.\stop_all.ps1
```

This stops FastAPI and MongoDB. MySQL runs as a separate Windows service.

## First-time setup

### 1. Install the prerequisites

| Software | Requirement |
|---|---|
| Git and Python | Git for cloning and Python 3.11 or later with pip |
| MySQL Server | Version 8 or later with the MySQL command-line client and the root password |
| MongoDB Community Server | Version 6 or later, preferably installed as a Windows service |
| Flutter SDK | A release with Dart 3.13.7 or later within Dart 3, as specified in [pubspec.yaml](mobile/pubspec.yaml) |
| Chrome | Browser demo |
| Android Studio and Android SDK | Android emulator or phone builds |

Start MySQL and MongoDB before creating the demo database. If you use a standalone MongoDB installation, adjust the executable, data and log paths near the top of [start_all.ps1](start_all.ps1) for your computer.

```powershell
git --version
python --version
flutter doctor
```

### 2. Clone and configure the project

Run these commands in the parent directory where you want the project installed.

```powershell
git clone https://github.com/Jhenkar-HN/Smart-Complaint-Management-System.git
Set-Location Smart-Complaint-Management-System
Copy-Item .env.example .env
python -c "import secrets; print(secrets.token_urlsafe(48))"
notepad .env
```

Set `MYSQL_ROOT_PASSWORD` to your local MySQL root password and `SECRET_KEY` to the generated value. Save the file. Keep `.env` private. The application account settings in [.env.example](.env.example) correspond to [sql/security.sql](sql/security.sql).

For a local installation, check these settings in the copied file:

```dotenv
MYSQL_HOST=localhost
MYSQL_PORT=3306
MYSQL_DATABASE=campus_complaint_db
MONGODB_URI=mongodb://localhost:27017
MONGODB_DATABASE=campus_complaint_logs
API_PORT=8000
```

### 3. Install backend dependencies

From the cloned project root, run:

```powershell
python -m venv backend\venv
.\backend\venv\Scripts\python.exe -m pip install -r backend\requirements.txt
```

### 4. Initialize a fresh demo database

**Use this command only with a fresh demo environment.** It replaces the configured MySQL project database, clears the project's MongoDB collections and removes uploaded photos. The `-SkipBackup` flag skips the automatic backup. For an existing installation, use [Daily startup](#daily-startup).

```powershell
.\reset_demo.ps1 -Rebuild -SkipBackup
```

The script applies the SQL schema, triggers, procedures, escalation event, views, indexes and access grants, then loads sample complaints and demo accounts.

### 5. Train both NLP models and launch

```powershell
.\backend\venv\Scripts\python.exe backend\nlp\train.py
.\start_all.ps1
```

Check [API health](http://localhost:8000/health). Open a second terminal in the cloned project root and run:

```powershell
Set-Location mobile
flutter pub get
flutter run -d chrome
```

For future launches, use the [daily startup commands](#daily-startup) with your cloned folder's path.

## Backup and maintenance

Run these commands from the project root as needed.

| Task | Command |
|---|---|
| Create a timestamped backup of both databases and photos | `.\backup.ps1` |
| Replace demo data and clear uploads after an automatic backup | `.\reset_demo.ps1` |
| Check Flutter installation | `flutter doctor` |
| List available devices | `flutter devices` |

See the [project README](README.md) for backup restoration, test suites and Firebase configuration, and the [mobile guide](mobile/README.md) for Android APK builds.
