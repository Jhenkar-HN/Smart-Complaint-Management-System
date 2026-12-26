# Smart Campus Resource & Complaint Management System: Resume Details

This file holds the facts about this project for a resume. Give the whole file to an LLM or agent along with the prompt in section 9. Every number here comes from the project's code and its test report (`docs/test_report.md`). The LLM should use only these facts and invent nothing.

---

## 1. One-line summary

A full-stack, mobile-first system for reporting and resolving campus facility complaints. It has a Flutter Android app, a FastAPI backend, a MySQL 8 database in 3NF with triggers, stored procedures and scheduled escalation, MongoDB for logs and photo metadata, and an NLP module that suggests category, priority, room and asset from free-text complaints.

## 2. Context

- **Course:** CD252IA Database Management Systems, 5th semester, Department of CSE, RV College of Engineering
- **Type:** Academic course project (Experiential Learning)
- **Duration:** Fill in (e.g. Aug 2026 to Nov 2026)
- **Team / role:** Fill in (e.g. "Team of N; I built the database layer, backend and Android app")
- **Link:** [GitHub repository](https://github.com/Jhenkar-HN/Smart-Complaint-Management-System)

## 3. Tech stack (for a "Tech:" line)

Flutter (Dart, Provider), FastAPI (Python 3.11+), MySQL 8, MongoDB, scikit-learn (TF-IDF, calibrated linear SVM and Logistic Regression), RapidFuzz, JWT, bcrypt, Firebase Cloud Messaging (wired in but not yet configured), pytest, PowerShell automation

**Keywords for ATS:** REST API, relational database design, ER modelling, normalization (3NF), stored procedures, triggers, event scheduler, views, indexing, query optimization (EXPLAIN), ACID transactions, role-based access control (RBAC), JWT authentication, NoSQL, polyglot persistence, NLP, text classification, mobile app development, Android, unit testing, end-to-end testing

## 4. Project metrics and [recorded test results](docs/test_report.md)

| What | Figure |
|---|---|
| MySQL tables (3NF, full referential integrity) | **16** |
| Triggers (status-transition validation, audit trail, asset status sync) | **6** |
| Stored procedures (with transactions and rollback on error) | **5** |
| Views for analytics and reporting | **8** |
| Named indexes, checked with EXPLAIN | **27** |
| Scheduled event | Auto-escalates overdue complaints **every 30 minutes** |
| MongoDB collections (activity logs, photo metadata, notifications, NLP results) | **4** |
| HTTP operations (8 routers plus the root and health routes, including upload aliases) | **43** |
| User roles with RBAC | **5** (Student, Faculty, Maintenance Staff, Authority/HOD, Admin) |
| Flutter app screens | **8** (login, register, home, create complaint, complaint detail, notifications, analytics dashboard, admin management) |
| Seeded campus model | 3 buildings, **67 rooms**, **1,475 assets**, 64 demo complaints |
| Backend and database tests (pytest) | **133 passed in the original run**, 25 NLP tests passed in the follow-up |
| Flutter tests (`flutter analyze` clean) | **49 passing** |
| Live end-to-end test suite against the running API | All checks passing |
| NLP category accuracy | **93.3%** on an independent hold-out (30 rows); 91.57% on the original 83-row test split |
| NLP asset detection | **93.3%** on the hold-out |
| NLP priority accuracy | **63.3%** on the hold-out; 72.1% (± 4.3) with 5-fold cross-validation |
| SQL code (schema, triggers, procedures, views, events, seed) | about 1,500 lines |

## 5. Features (what the system does)

- **Complaint lifecycle** enforced in the database: Registered → Assigned → In Progress → Resolved → Feedback → Closed or Reopened. Triggers reject invalid status jumps.
- **Automatic escalation:** a MySQL Event Scheduler job finds overdue complaints every 30 minutes and escalates them to the HOD. The app is then notified.
- **NLP "AI Detect":** the user types a complaint in plain English and the app suggests the category, priority, room and asset. A calibrated linear SVM predicts category from word and character TF-IDF. Logistic Regression suggests priority, and RapidFuzz fuzzy-matches room and asset names. Safety rules can only raise priority (e.g. "sparks" → high). The user can always change the suggestion.
- **Role-based workflows:** students and faculty report and track complaints and give feedback. The HOD assigns work, watches escalations and views analytics. Maintenance staff update task status and upload completion photos. The admin manages users, rooms and assets.
- **Analytics dashboard** built on SQL views: complaints per building and per room, average resolution time, staff workload, recurring faults per asset, and escalation count.
- **Photo uploads** for reports and for completed work, with metadata kept in MongoDB.
- **Full audit trail:** a history table in MySQL, written by triggers, plus activity logs in MongoDB.
- **Security:** JWT auth, bcrypt password hashing, parameterized queries only, input validation, rate limiting of failed logins, and least-privilege database accounts. The app's DB user cannot run a direct UPDATE on complaints and must go through stored procedures.
- **Operations:** one-command start and stop scripts, plus demo reset, backup and restore scripts.
- **Demo tooling:** [PowerShell monitoring](watch_db.ps1) follows complaint, assignment and history rows in MySQL. The [MongoDB helper](scripts/mongo_tools.py) displays recent documents and supports filtering by ID.
- **Mobile client:** handles an unreachable server and offline states, and its layouts were tested on narrow phone screens.

## 6. Engineering decisions worth mentioning

1. **Polyglot persistence.** MySQL is the system of record for anything that needs integrity and transactions. MongoDB holds high-volume, schema-flexible data such as logs, notifications and NLP outputs.
2. **Business rules in the database, not only the API.** Triggers and procedures enforce valid state changes, so a bug in the API, or a direct SQL client, cannot corrupt the workflow.
3. **Least privilege.** Separate `app_user`, `migration_admin` and `readonly_user` accounts. The app account can change complaints only through procedures.
4. **Honest ML evaluation.** The priority model was tuned with 5-fold cross-validation on the training split only and frozen (hash recorded) before it was scored on an independent hold-out. The hold-out showed no gain over keyword rules (63.3% both), and this was reported instead of tuning on the test set. This is a good interview story about avoiding data leakage.
5. **Reproducible demo data.** A fixed seed gives the same 64 complaints and IDs on every reset, built from the college's real building and lab layout.

## 7. Ready-made resume bullets (choose 3 or 4)

- Built a full-stack campus complaint management system with a **Flutter** Android app, a **FastAPI** REST API (**43 endpoints**) and a **MySQL + MongoDB** data layer, serving **5 user roles** under role-based access control.
- Designed a **16-table MySQL schema in 3NF** with **6 triggers, 5 stored procedures, 8 views and 27 indexes**, enforcing the complaint lifecycle and audit trail at the database level.
- Automated SLA handling with a **MySQL Event Scheduler** job that escalates overdue complaints to the HOD **every 30 minutes**, with in-app notifications.
- Built an **NLP module** (TF-IDF, calibrated linear SVM and Logistic Regression, RapidFuzz) that suggests complaint category and asset from free text with **93.3% accuracy** on an independent hold-out set.
- Hardened the system with **JWT + bcrypt** auth, parameterized SQL, login rate limiting and **least-privilege DB accounts** that can change complaints only through stored procedures.
- Wrote **automated tests** (including 25 NLP and 49 Flutter tests) plus a live end-to-end suite, and scripted one-command startup, reset, backup and restore.
- Built an **analytics dashboard** on SQL views showing resolution time, staff workload, recurring asset faults and escalations per building.

**Short version (2 bullets, for a crowded resume):**
- Built a Flutter + FastAPI + MySQL/MongoDB campus complaint system with 5-role RBAC, a 16-table 3NF schema, 6 triggers, 5 stored procedures and auto-escalation run by the MySQL Event Scheduler.
- Added an NLP module (TF-IDF, calibrated linear SVM and Logistic Regression) that suggests complaint category and asset with 93.3% hold-out accuracy; covered the system with automated backend and Flutter tests.

## 8. Claims to avoid (they are not true yet)

- Do **not** say it is deployed, in production, or used by real students or staff. It is a course project run on a laptop and an Android emulator.
- Do **not** say it runs on iOS, or that real push notifications work. FCM is wired in but needs a Firebase project.
- Do **not** quote the 80% or 96.7% priority figures as model accuracy. Those came from biased splits. Use 63.3% (hold-out) or 72.1% (cross-validation) if you mention priority at all.
- Do **not** quote room-matching accuracy as high. It fell to 66.7% after the campus layout changed, because the benchmark sentences name old rooms.
- Do **not** claim user counts, uptime or performance numbers (requests per second, latency). None were measured.

## 9. Prompt to give an LLM

> Using only the facts in this file, write a resume project entry for "Smart Campus Resource & Complaint Management System". Give a title line with the tech stack, then 3 to 4 bullet points, each under 25 words, starting with a strong action verb and including a number where one is available. Target role: [e.g. Software Engineer intern / Backend Developer / Data Engineer]. Do not invent metrics, users or deployment claims, and follow section 8. Also give a 2-bullet short version and a 2-sentence project description for LinkedIn.

**Adjust the focus to the role:**
- **Backend or database roles:** lead with the schema, triggers, procedures, event scheduler, indexing and least privilege.
- **Mobile roles:** lead with the Flutter app, the 8 screens, offline and unreachable-server handling, and photo uploads.
- **ML or data roles:** lead with the NLP pipeline, cross-validation and the honest hold-out evaluation.
- **Full-stack roles:** use the first bullet in section 7, then one bullet each for the database, NLP and testing.

## 10. Interview talking points

- **Why two databases?** MySQL for transactional integrity on complaints, assignments and history. MongoDB for append-heavy, flexible logs and metadata that never need joins.
- **How is an invalid status change stopped?** A BEFORE UPDATE trigger checks the transition and raises a SIGNAL error. The app user also has no direct UPDATE right and must call a procedure.
- **How does escalation work?** A MySQL event runs every 30 minutes, finds complaints past their deadline, marks them escalated and writes history. The API then sends notifications.
- **How was normalization done?** Functional dependencies were listed for each relation and the schema decomposed step by step to 3NF (see `docs/normalization.md`).
- **What would you improve?** More real labelled complaint text for the priority model, real FCM push, deployment on a server with HTTPS, and room matching that handles vague phrases such as "the lab upstairs".
