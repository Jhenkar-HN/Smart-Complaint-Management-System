# Test & Verification Report

**Smart Campus Resource & Complaint Management System**
**Date**: November 7, 2026 (updates the November 6 report)
**Environment**: Windows 11, PowerShell 5.1, Python 3.13.14, MySQL Server 8.4.9, MongoDB Community 9.0.4, Flutter 3.47.9 (Dart 3.13.7)

The summary below comes from commands run on November 7. The database had been reset that day, and the emulator run in section 9 had added one complaint before the tests ran. Details not re-measured are from the November 6 run on a freshly reset database.

---

## Changes since the recorded run

### Category classifier follow-up

The original 83-row test split stayed fixed. All 76 extra synthetic complaints went into training, bringing it to 408 rows. Each fold fitted its own word and character TF-IDF features. The winning model had the highest mean macro F1, giving each category equal weight.

| Classifier | Five-fold accuracy | Five-fold macro F1 |
|---|---:|---:|
| Logistic Regression | 86.29% | 86.34% |
| Complement Naive Bayes | 86.04% | 86.02% |
| Calibrated linear SVM | 86.78% | 86.89% |

The SVM classified 76/83 correctly (previously 69/83). The separate benchmark stayed at 28/30 and the development set at 29/30. Neither benchmark had a category training match at the 90% fuzzy similarity cutoff. These synthetic benchmarks have been inspected before, so a new real-world sample is needed to estimate deployment performance.

“The projector in Classroom 201 is not working.” now yields Equipment at 80.2%, the same result as removing the location. Flutter applies a 60% review threshold as a UI policy. Targeted verification passed 25 NLP tests and all 49 Flutter tests.

### Other updates

The [narrow-screen test](../mobile/test/narrow_screens_test.dart) now scrolls to the Recurring Faults card. The Android app also has a Smart Campus launcher icon. The [live database demo](../README.md#live-database-demo) explains how to inspect MySQL and MongoDB during the workflow. The [rendered ER diagram](../report/figures/fig3_er.png) is available alongside the report.

The counts below describe the original run. To check the updated layout, run `flutter test test/narrow_screens_test.dart` from `mobile/`.

## 1. Summary

| Check | Command | Result |
|---|---|---|
| Backend and database tests | `python -m pytest` | **133 passed, 0 failed** |
| Live end-to-end against the running API | `python tests\e2e_live.py` | **All checks passed** |
| Flutter static analysis | `flutter analyze` | **No issues** |
| Flutter widget and unit tests | `flutter test` | **47 passed, 0 failed** |
| NLP evaluation | `python backend\nlp\evaluate.py` | See section 4. **Priority on the hold-out is still 63.3%** |
| Android APK | `flutter build apk --debug` | **Built: 155.2 MB** |
| Main flows on an Android emulator | Driven with adb and uiautomator | **Passed after fixes; see section 9** |
| Real push to a phone | n/a | **Not tested: needs a Firebase project** |
| Run on a physical phone | n/a | **Not confirmed by this report** |

### What could not be verified
- **Physical phone.** The emulator shows the APK works on Android 37, but not on a real device, its camera, or other Android versions.
- **Real FCM delivery.** Tested only with a mocked Firebase client. That proves the correct calls are made and that failures are contained. It does not prove a phone receives a push.
- **Phone networking.** The API answers on the laptop's Wi-Fi IP, but only from the same laptop. The emulator reaches the laptop through `10.0.2.2`, so the Wi-Fi network and firewall path were not exercised. There is no port 8000 firewall rule; an existing allow rule for this Python build covers Private and Public networks and may be enough. `firewall_open_8000.ps1` has not been run, because that needs Administrator.
- **Full setup from a fresh clone.** A clone was checked for the files setup needs and for the absence of secrets, but the steps were not run from it on another machine.
- **`mongod` Windows service branch** of `start_all.ps1`/`stop_all.ps1`, and **`mongodump`/`mongorestore`** branches of the backup scripts. Neither is installed here, so the code has not been run. The fallback paths were tested.
- **Docker option.** Not run. As written, `app_user` is restricted to `localhost`, so an API outside the container would be refused.

### Verified beyond the test suites
- **The Flutter web build was run in a browser against the live API over the laptop's Wi-Fi IP (`10.245.15.197:8000`).** Checked: a wrong URL gives a clear error; the connection test works; the URL survives a reload; login works; a protected photo displays. Not a substitute for testing on a phone.
- **The real MySQL event fired and led to a notification with nothing else calling the API.** With the event temporarily sped up, it created escalation rows, and the API's background task created one in-app notification per row within its 60-second cycle. All 18 rows mapped to exactly 18 notifications with distinct `escalation_id` values, and another cycle added none. The schedule was then restored to 30 minutes.
- **Backup and restore round trip.** After backing up, resetting and restoring, table counts, a checksum over complaints, MongoDB document counts, ObjectId and date types, photos, routines, triggers, views and the event were all identical, and a pre-backup photo was served again.
- **Clean install path.** `.\reset_demo.ps1 -Rebuild -SkipBackup` recreated everything from the `sql\` files, and all tests passed on the result. Resets give identical complaint data each time (checksum compared).

---

## 2. Independent Audit: Findings and Fixes

Each finding was first reproduced against the running system, then fixed, then covered by a test.

| Severity | Finding (as measured before the fix) | Fix |
|---|---|---|
| Critical | Anyone could register as `admin` and reach admin endpoints | Self-registration limited to student and faculty; admins create other accounts with `POST /admin/users` |
| Critical | Any student could change any complaint's status; staff could close a complaint and skip feedback | Only assigned staff, authority and admin may use `PATCH /status`, and only for in_progress and resolved |
| Critical | About 10 denied requests leaked all pooled connections: `/health` 503 and login 500 until restart | `ConnectionReleaseMiddleware` returns every connection when a request ends |
| High | Photos and `attachments_metadata.json` were readable with no token; the API exposed server paths | Replaced the static mount with an authorized route that accepts stored names only, with `nosniff` |
| High | Anyone could upload photos to any complaint, even a non-existent one, with any `photo_type` | Access is checked per complaint; completion photos limited to assigned staff, authority and admin |
| High | Any faculty member could read any complaint by ID | Detail route uses the same visibility rules as the list |
| High | `status_history` named the reporter as actor for assignments, and repeating a status overwrote the last row | Procedures pass the actor to the trigger through session variables; rows are never edited; a repeated status is refused |
| High | Reassigning an `in_progress` complaint always failed (procedure allowed it, trigger refused it) | Trigger allows it; reassigning an `assigned` complaint is now logged too |
| High | Empty `SECRET_KEY` was accepted; copying `.env.example` crashed the API on startup | API refuses a missing, short or placeholder key; comma-separated lists now parse |
| High | `app_user` could `UPDATE complaint` and `UPDATE users SET role_id` directly | Removed; only DEFINER procedures change complaints, and other UPDATEs are column-level |
| Medium | No login rate limit, although documented | Failed logins limited per client and email; returns 429 |
| Medium | Bad input returned 500 with MySQL error text | Validated with Pydantic; rule errors return 400 with their message; others return a generic 500 |
| Medium | Photos could never display in the app (wrong URL, no token) | API returns the correct path; app sends the token |
| Medium | Failed logins showed no message and reset the form; a wrong server URL could hang | Login screen stays mounted; timeouts and clear errors added |
| Medium | Server URL was lost on restart, and the gear icon was nearly invisible | URL is saved; bare IP accepted; connection test added; icon colour fixed |
| Medium | `NLP_ENABLED` was never read | `/nlp/suggest` returns 503 when off; complaints still work |
| Medium | Escalations from the event notified nobody; push code did not exist | Notifier abstraction and a background poll (see README) |
| Medium | Escalation exited early if no authority existed (cursor `done` flag already set) | Flag is reset before the loop; regression test added |
| Gap | No complaints-per-room analytics; average resolution time not shown in the app | Added the view, endpoint and dashboard sections |
| Gap | Escalation went to the first authority, with no link to location | `building.authority_id`, falling back to any authority, then admin |
| Data | Seed wrote every status change twice (145 duplicates) and overwrote `closed_at` with the seed time, so resolution times were wrong | Seed now stamps the trigger's row, sets `closed_at` afterwards, and uses a fixed random seed: 0 duplicates, realistic averages (37.6 to 46 hours) |
| Data | Seeded open complaints were up to 15 days old, so the event kept escalating them (up to level 6) and flooded notifications | Open complaints are now 1 to 6 hours old, with only 3 high-priority complaints deliberately overdue; see section 8 |
| Docs | Claimed endpoints that do not exist, Riverpod/dio/repository pattern, "logs all requests", BCNF/5NF, "no denormalization", 5 MB limit | Corrected. The app's priority dialog also showed the wrong escalation hours (72/48/24, actual 168/96/48) |

**Checked and found sound:** all queries are parameterized (no SQL injection paths found); `alg=none` and empty-key tokens are rejected; path traversal returns 404; `app_user` cannot DROP, GRANT, DELETE complaints or read `mysql.user`; roles come from MySQL on each request; both benchmark files have no near-copies in the training data.

---

## 3. Test Coverage

| File | Tests | Covers |
|---|---:|---|
| `tests/test_api.py` | 15 | Login for all roles, campus room layout, full lifecycle, analytics, RBAC, injection payloads, upload validation, notifications, MongoDB outage, admin CRUD |
| `tests/test_audit_fixes.py` | 46 | One regression test or more for each audit finding above |
| `tests/test_database.py` | 30 | Triggers, procedures, rollback, escalation and its targets, grants (15 denied statements), DEFINER rights, views |
| `tests/test_nlp.py` | 23 | Models, category, safety rules and false alarms, keyword fallback, fuzzy matching |
| `tests/test_notifications.py` | 19 | Push on assignment, status change, feedback and escalation; failures contained; dead tokens; device token endpoints |
| **Total** | **133** | |
| `mobile/test/` | 47 | All main screens, server URL handling, failed login behaviour, expired session, unreachable server, photo resizing, status dialog with a completion photo, every screen at phone width |

A test passing does not mean a feature was checked on a device. The Flutter tests use a mocked HTTP client, and push tests use a mocked Firebase client.

---

## 4. NLP Evaluation Report & Honesty Analysis

Executed using: `& "backend\venv\Scripts\python.exe" backend\nlp\evaluate.py`

### A. Datasets
| File | Rows | Purpose | How it was made |
|---|---|---|---|
| `data/complaints_labelled.csv` | 415 | Train and test the category classifier | Generated by template script (`backend/nlp/expand_dataset.py`) |
| `data/priority_labelled.csv` | 297 (100 high, 100 medium, 97 low) | Train and test the priority classifier | Written by the AI assistant from a labelling policy, not by real users or labelled by the team |
| `tests/nlp_samples.csv` | 30 | Development benchmark | **Not independent:** the old keyword rules were tuned against this file |
| `tests/nlp_holdout.csv` | 30 | Fresh hold-out | Never used for training or for choosing settings |

**Labelling policy for priority:** high = risk to people or loss of an essential service; medium = something is broken and disrupts use; low = cosmetic, minor or a routine request.

**Leakage check:** `evaluate.py` compares the training file with both benchmark files without printing them. Result: 0 of 30 rows in each benchmark file have a near-copy (similarity of 90 or more) in training. One disclosure: before writing the training file, the assistant had seen one hold-out row (in a `git diff`) and the examples quoted in the previous version of this report, and avoided reusing their wording.

### B. Priority: before and after
The priority suggestion now uses TF-IDF + Logistic Regression, with safety rules that can only raise a result to high. Settings were chosen by 5-fold cross-validation on the training split only (`C=10`, single words). The model file was frozen (hash `98AD11E3131F17C7`) before the hold-out was scored, and it was not changed afterwards.

| Priority accuracy | Old keyword rules | New: model + safety rules | Notes |
|---|---:|---:|---|
| Held-out 20% of `priority_labelled.csv` (60 rows) | 41.7% (25/60) | **80.0% (48/60)** | Same author wrote train and test rows, so this is optimistic |
| 5-fold cross-validation, model alone (297 rows) | n/a | 72.1% (+/- 4.3) | The most stable estimate on that file |
| `tests/nlp_holdout.csv` (30 rows, unbiased) | 63.3% (19/30) | **63.3% (19/30)** | **No improvement in the headline number** |
| `tests/nlp_samples.csv` (30 rows, development) | 96.7% (29/30) | 63.3% (19/30) | The old figure came from rules tuned to this file |

**The honest conclusion:** on the only independent test, overall priority accuracy did not improve. The weakness is still there and we did not tune further, because that would turn the hold-out into another development set. With 30 rows, one sentence is worth 3.3 percentage points, so this measurement is rough.

**What did change is the type of error.** Hold-out confusion matrices (rows are the true label):

```text
Old keyword rules               New: model + safety rules
        high medium low                 high medium low
high       7      0   1         high       8      0   0
medium     1      3   7         medium     2      9   0
low        0      2   9         low        3      6   2
```

| Hold-out recall | Old rules | New |
|---|---:|---:|
| high | 7/8 | **8/8** |
| medium | 3/11 | **9/11** |
| low | 9/11 | **2/11 (much worse)** |

The new method no longer misses high-priority complaints in this sample and is much better on medium, but it **rates most low-priority complaints as medium or high**. Precision for high is 8/13, so it raises false alarms. In a real system, over-prioritising is the safer direction, but it would waste staff time and is a real limitation.

Priority is only ever a suggestion: the reporter sees it and can change it before submitting, and an authority can change it later.

Held-out split detail for the new method (60 rows):

```text
              precision    recall  f1-score   support
        high      0.655     0.950     0.776        20
      medium      0.938     0.750     0.833        20
         low      0.933     0.700     0.800        20
```

### C. Category, room and asset (unchanged by this work)
| Metric | Held-out split | `nlp_samples.csv` | `nlp_holdout.csv` |
|---|---:|---:|---:|
| Category | 83.13% (69/83) | 96.7% (29/30) | 93.3% (28/30) |
| Room match | n/a | 70.0% (21/30), was 100% | 66.7% (20/30), was 100% (see section 12) |
| Asset match | n/a | 86.7% (26/30) | 93.3% (28/30) |

The hold-out category score being higher than the held-out split is not evidence that the model is better than 83%. Thirty rows is too few to conclude that, and the split comes from template sentences. The hold-out room and asset rows were written using the real room and asset names in the seed data, so those scores do not show performance on vague descriptions such as "the lab upstairs".

### D. Limits to state plainly
- None of the data comes from real users. All of it is synthetic.
- `confidence` in the API refers to the category prediction only. Priority has no confidence value.
- `NLP_ENABLED=false` makes `/nlp/suggest` return 503, and complaints can still be filed by hand (tested).
- If the priority model file is missing, the keyword rules take over (tested). If the category model is missing, the API returns `electrical` with confidence 0.
- Model `.pkl` files are gitignored. After a fresh clone, run `backend\nlp\train.py`.

---

## 5. Live End-to-End Output (`tests/e2e_live.py`)

Against the running API with MySQL and MongoDB. IDs are looked up at runtime, so this works after a reseed. This transcript is from November 6. The November 7 run also passed every check; it differed in IDs (#113 and #114) and in the staff notification count (32).

```text
﻿======================================================================
 SMART CAMPUS SYSTEM: LIVE END-TO-END VERIFICATION
 Target API: http://localhost:8000
======================================================================
Health check: {'status': 'healthy', 'mysql': True, 'mongodb': True, 'push': 'log'}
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
    [OK] Student forbidden from PATCH /complaints/{id}/status -> 403
    [OK] Student forbidden from uploading to another student's complaint -> 403
    [OK] Self-registration as admin refused -> 403
    [OK] 25 denied requests in a row: API and connection pool still healthy
[+] All RBAC 403 forbidden constraints verified successfully.

======================================================================
 2. FULL COMPLAINT LIFECYCLE & REOPEN WORKFLOW
======================================================================

[*] Step 1: Student creates new complaint...
    [OK] Complaint #112 created with status 'registered'

[*] Step 2: Authority assigns complaint to Staff 1 (Ramesh)...
    [OK] Complaint #112 assigned to staff_id=3, status='assigned'

[*] Step 3: Staff 1 moves complaint to in_progress...
    [OK] Complaint #112 updated to status='in_progress'

[*] Step 4: Staff 1 uploads completion photo and marks resolved...
    [OK] Completion photo uploaded successfully
    [OK] Photo refused without a token, served to the reporter
    [OK] Complaint #112 updated to status='resolved'

[*] Step 5: Student rejects resolution via feedback (rating=2, accept=False)...
    [OK] Complaint #112 rejected and status is now 'reopened'

[*] Step 6: Admin reassigns reopened complaint to Staff 2 (Suresh)...
    [OK] Complaint #112 reassigned to staff_id=4, status='assigned'

[*] Step 7: Staff 2 moves complaint to in_progress...
    [OK] Complaint #112 updated to status='in_progress'

[*] Step 8: Staff 2 marks complaint resolved...
    [OK] Complaint #112 updated to status='resolved'

[*] Step 9: Student accepts resolution with 5 stars (accept=True)...
    [OK] Complaint #112 closed successfully at 2026-11-06T21:37:21

[*] Step 10: Verifying status history audit trail...
    [OK] Status history recorded 9 transitions in MySQL, with the real actor:
        None         -> registered   (by user 12): Complaint created
        registered   -> assigned     (by user 2): Please attend immediately
        assigned     -> in_progress  (by user 3): Arrived at Classroom 101 with tools
        in_progress  -> resolved     (by user 3): Replaced faulty switch capacitor
        resolved     -> reopened     (by user 12): Fan regulator is still sparking when turned to speed 5
        reopened     -> assigned     (by user 1): Second inspection required, senior electrician assigned
        assigned     -> in_progress  (by user 4): Complete wiring harness overhaul
        in_progress  -> resolved     (by user 4): Entire regulator box and wiring replaced. Tested at all 5 speeds.
        resolved     -> closed       (by user 12): Working smoothly without any sparks now. Thanks!

======================================================================
 3. AUTOMATIC ESCALATION & NOTIFICATIONS
======================================================================

[*] Creating high-priority complaint for escalation test...
    [OK] Created complaint #113 (initial escalation_level=0)
    [OK] Backdated complaint #113 created_at by 72 hours

[*] Triggering run-escalation-check via POST /analytics/run-escalation-check...
    [OK] Stored procedure run_escalation_check() completed via API
    [OK] Verified in MySQL: complaint #113 escalated to level 1
    [OK] Authority verified complaint #113 appears in /analytics/escalations

[*] Verifying notification delivery in GET /notifications...
    [OK] Staff fetched 30 notification(s) from MongoDB
    [OK] Sample notification: title='Feedback Received', id='6aedfb39a0e08b43e20a6e8f', read=False
    [OK] PATCH /notifications/6aedfb39a0e08b43e20a6e8f/read successfully set read=True

======================================================================
 [+] ALL LIVE END-TO-END VERIFICATION CHECKS PASSED SUCCESSFULLY
======================================================================
```

Note the audit trail: the assignment is attributed to user 2 (the authority) and the reassignment to user 1 (the admin). Before the fix, both were attributed to the reporter.

---

## 6. Flutter

```text
> flutter analyze
No issues found!

> flutter test
00:06 +47: All tests passed!

> flutter build apk --debug
√ Built build\app\outputs\flutter-apk\app-debug.apk
```

---

## 7. Database Verification

| Check | Result |
|---|---|
| Objects | 16 tables, 8 views, 6 triggers, 5 procedures (all `SQL SECURITY DEFINER`), 1 event, 27 named indexes |
| Event | `evt_escalation_check` ENABLED, every 30 minutes, `event_scheduler = ON`; confirmed firing (section 1) |
| `app_user` | Denied: UPDATE on complaint, assignment, feedback, escalation_log; `users.role_id`, `users.password_hash`; INSERT on status_history, assignment, feedback, escalation_log; DELETE on complaint, users; DROP; `mysql.user`. Allowed: the five procedures |
| Host | `app_user`, `migration_admin` and `readonly_user` exist on `localhost` only |
| Secrets | `.env` is gitignored, as are `backups/`, `firebase_credentials.json` and `google-services.json` |
| Index effect | `WHERE status='assigned' AND priority='high' ORDER BY created_at`: about 64 rows with filesort without the indexes; about 7 rows with no filesort with `idx_complaint_status_priority_created` |

`security.sql` and `.env.example` contain a default `app_user` password. That is acceptable for a local demo but must be changed for anything else.

---

## 8. Escalation Flood Check (November 7, 2026)

**IDs in sections 8 and 9 are from before the room layout changes in sections 10 and 12.** The overdue complaints are now #60, #61 and #62, and the next new complaint is #65. The escalation event was not re-watched after that change, but a fresh reset again shows exactly 3 overdue complaints.

After `.\reset_demo.ps1` with the changed seed, the real event was watched at its normal 30-minute schedule, with nothing speeding it up. The seed had 68 complaints, no timestamps in the future, and exactly 3 overdue (#64, #65, #66: high, 72 hours, limit 48). Open complaints were 1 to 5.5 hours old, resolved 3 to 9 days and closed 10 to 76 days.

| Time | Event | `escalation_log` rows | Highest level | Escalation notifications |
|---|---|---:|---:|---:|
| 19:24:00 | After the reset | 0 | 0 | 0 |
| 19:34:28 | First firing | 3 | 1 | 0 |
| 19:35:09 | API's 60-second poll | 3 | 1 | 3 |
| 20:04:28 | Second firing, 30 minutes later | **3** | **1** | **3** |

The final reading, 90 seconds after the second firing, was unchanged. The log holds one level 1 row each for #64, #65 and #66. Before this change, the same event took complaints as far as level 6.

The three seeded complaints start at 72 hours old. Level 2 requires more than 96 completed hours, so they become eligible 25 hours after reset. Other high-priority complaints become eligible at 49 completed hours of age. The scheduler checks every 30 minutes.

---

## 9. Android Emulator Run (November 7, 2026)

The debug APK was installed on the `Medium_Phone_API_37.0` emulator (Android API 37, WHPX acceleration) and driven with adb and uiautomator against the live API at `http://10.0.2.2:8000`. The checks were manual, not an automated suite.

| Flow | Result |
|---|---|
| Server URL: dead IP, then the real one | Clear error for the dead IP; "Connected" for the real one; saved |
| Login with a dead server URL | "Cannot reach the server" message; login screen stays usable |
| Login as student, authority, staff, faculty and admin | All five reach the correct home screen |
| AI Detect | electrical, high, Classroom 101 |
| Complaint with a gallery photo | A 10.3 MB, 4000x3000 photo arrived as 988 KB, 1600x1200; complaint #69 |
| Protected photo display | Shown on the detail screen with the token |
| Camera | Permission prompt appeared; a photo from the virtual camera returned to the form. It was not submitted |
| Assign, in progress, resolved with completion photo, accept with feedback | #69 reached `closed`, and the audit trail named each actor |
| Notifications | HOD saw exactly the 3 escalations; student saw each status change |
| Analytics | Dashboard figures shown as HOD |

**Bugs this found, all fixed with regression tests in `mobile/test/`** (`offline_test.dart` and `screens_test.dart`). The tests failed before each fix, apart from the time limit and resize checks, which were written with their fixes.

| Bug | Fix |
|---|---|
| Picking a completion photo blanked the whole status dialog, leaving staff stuck | Removed the preview's infinite width, which `AlertDialog` cannot measure |
| Unreachable server: endless spinner on the detail screen, stuck Submit button, and no message on assign, status, priority or feedback | These calls now return a failure the screens already show |
| Most requests had no time limit | `TimeoutClient` gives every request 30 seconds |
| A failed photo upload still reported success | The message now says the photo could not be uploaded |
| Completion photos were not resized, so a large one could exceed the 10 MB limit | Both pickers share `pickComplaintPhoto` (1600 px, quality 85) |

**Not covered:** denying the camera permission; reopening on the emulator (`tests/e2e_live.py` covers it through the API); loss of connection while logged in, which is covered only by the Flutter tests. The emulator process itself crashed once (`qemu-system-x86_64.exe`, not the app) with software rendering, and ran normally afterwards with `-gpu auto`.

**Manifest review:** `INTERNET` and `usesCleartextTraffic` are present, so the local HTTP API works. `CAMERA` is requested at runtime. Gallery photos use the Android photo picker, which needs no storage permission on Android 13+, so `READ_EXTERNAL_STORAGE` has no effect there. It is harmless and was left as is.

---

## 10. Laboratory Building Layout Change (November 7, 2026)

The seed now follows the college's lab table: L1 to L4 on the ground floor, L5 to L10 on the first, and L11 to L14 plus PG labs L15 and L16 on the second, with a washroom on each floor. The table gives no subjects, so the subject names are placeholders kept from the earlier seed, in order. Two extra labs changed the fixed random sequence, so a reset now gives 66 complaints (was 68), 72 rooms and 1453 assets.

Results after the change: `pytest` **132 passed**; `tests/e2e_live.py` **all checks passed**; NLP hold-out unchanged (category 93.3%, priority 63.3%, room 100%, asset 93.3%). No timestamps are in the future. The Flutter app needed no change for this, because it loads rooms from the API.

---

## 11. Overflow on a Physical Phone (November 7, 2026)

The first screenshots from a real phone showed the app running against the API, with "RIGHT OVERFLOWED" stripes on complaint cards and in the room dropdown. These were reported by the project team from their phone; the team has not yet confirmed the full flows on it.

**Cause:** rows and dropdowns assumed their contents would fit: complaint card tags with an "ESCALATED" badge, and long room names such as `Classroom Building Floor 0 Staircase (C0ST)`.

**Fix:** tags now wrap onto a second line, and section titles can wrap. The new complaint form's dropdowns use the field's full width and grow to two lines for long names. On complaint cards the staff name has its own line, because it was squeezing the room name out of view. The first version of the dropdown fix removed the stripes but clipped the name to one line; the emulator check caught that, and it was fixed too.

**Tests:** `mobile/test/narrow_screens_test.dart` opens every screen at 360 pixels wide with long data, as all 5 roles for home and complaint detail. 12 of its 16 layout tests failed before the fix. A further test checks that the room field grows, and it was confirmed to fail with that fix turned off. All pass now. They do not open dialogs or dropdown menus.

**Seen on the emulator** at 360 dp wide with text size 1.3x: complaint cards, complaint detail, the room field with the long name selected and the open room menu, with no overflow in the logs. The fixed APK has not yet been checked on the physical phone.

---

## 12. Campus Room Layout Change (November 28, 2026)

Requested by the project team to match the college:
- **Classroom Building:** now 5 floors, Classroom 001 to 004 on the ground floor up to 401 to 404 on the 4th.
- **Laboratory Building:** labs named by number (Lab 1 to Lab 14, PG Lab 15 and 16) instead of placeholder subjects.
- **Staff Room Building:** HOD Office and Office Room on the ground floor, and one Staff Room on each floor above (faculty now share them).
- **Shorter names:** washrooms, staircases and lifts are named simply "Washroom", "Staircase" and "Lift", as the building and floor are chosen first. The app's Room list shows the room name only.

A new room type `office` was added to `schema.sql`, the API and the admin screen, so the database was rebuilt with `reset_demo.ps1 -Rebuild`. Rooms are now listed in natural order ("Lab 5" before "Lab 10", then washroom, staircase and lift), and assets in the order they were created. A reset now gives 64 complaints, 67 rooms and 1475 assets; the overdue complaints are #60, #61 and #62.

Results: `pytest` **133 passed**, including a new test of the room layout and order; `tests/e2e_live.py` **all checks passed**; `flutter analyze` clean and **47 Flutter tests passed**; APK rebuilt.

**NLP room matching fell from 100% to 66.7% (20/30) on the hold-out and 70.0% (21/30) on the development set.** The matcher did not change. The benchmark sentences name rooms from the old layout, such as "DBMS Lab" and "Staff Room S103", which no longer exist. The benchmark files were not edited, because they must not be changed to suit the model. Category (93.3%), priority (63.3%) and asset (93.3%) results are unchanged.
