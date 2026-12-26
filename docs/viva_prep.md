# Viva Preparation

**Smart Campus Resource & Complaint Management System**

Every ID, output and error in the demo script comes from a dry run on a freshly reset database. If you change the seed or add data, the IDs may differ.

**Roles for two people**
- **Person A** drives the app (phone, or Chrome if the phone fails) and explains the workflow.
- **Person B** drives SQL and explains the database side. Swap for the second half if you want both to be seen speaking.

---

## 1. Before You Start

Run these 30 minutes before (see the full checklist in `README.md`):

```powershell
.\start_all.ps1
.\reset_demo.ps1
```

Open two MySQL windows side by side:

```powershell
# Window 1: root (for demonstrating)
& "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" -u root -p campus_complaint_db

# Window 2: the application's account (for showing what it cannot do)
& "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" -u app_user -p campus_complaint_db
```

Open the [ER diagram](../report/figures/fig3_er.png), [slides](../report/409,411.pptx) and the app login screen. Use the Level 2 diagrams to explain [registration](../report/figures/dfd_level2_register.png) and [assignment](../report/figures/dfd_level2_assign.png).

### Follow one complaint across both databases

In a separate PowerShell window at the repository root, start `.\watch_db.ps1`. Follow the complaint ID across the complaint, history and assignment tables as Person A updates the app. The display refreshes every three seconds. Press Ctrl+C to stop.

Use the actual ID in place of 65 below. The first command shows recent documents across all four collections. The second filters by ID.

```powershell
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py show
.\backend\venv\Scripts\python.exe scripts\mongo_tools.py show 65
```

NLP suggestions run before registration and can have a null complaint ID. Look for them in the unfiltered output. Activity logs match by entity ID, so check the entity type too.

**Demo accounts** (password `password123`): student `rahul.k@rvce.edu.in`, authority `hod.cse@rvce.edu.in`, staff `ramesh.m@rvce.edu.in`.

---

## 2. Ten-Minute Demo Script

### 0:00 Overview (1 minute, Person A)
Show the ER diagram and say:

> "Students and faculty report campus faults from a Flutter app. A FastAPI backend stores the system of record in MySQL, in 3NF with 16 tables, and uses MongoDB only for logs, photo metadata, notifications and NLP output. The business rules live in the database itself: triggers, stored procedures and a scheduled event."

### 1:00 Schema (1 minute, Person B, Window 1)
```sql
SHOW TABLES;              -- 24 rows: 16 tables + 8 views
DESCRIBE complaint;
SELECT COUNT(*) FROM complaint;   -- 64
```
Point out that `complaint` stores `room_id` but no building or floor column, and say that this is what 3NF means here.

### 2:00 Student files a complaint (1.5 minutes, Person A)
1. Log in as **rahul.k@rvce.edu.in**, then tap **Sign In**.
2. Tap **New Complaint** (bottom right).
3. In the description box, type: `Electrical switch board in Classroom 101 has loose wiring and keeps tripping`
4. Tap **AI Detect**. It suggests category *electrical* and priority *high*, and detects *Classroom 101*.
   - Say: "There's no keyword like 'sparks' here. A classifier trained on labelled complaints rates it high. It's only a suggestion, so the user can change it. Its accuracy is limited, and I can show you the numbers."
5. Choose **Building**: Classroom Building, **Floor**: Floor 1, **Room**: Classroom 101.
6. Tap **Submit Complaint**. On a freshly reset database this is **#65**.

Person B runs this to show that **a trigger** wrote the history row:
```sql
SELECT old_status, new_status, changed_by, remarks
FROM status_history WHERE complaint_id = 65;
-- NULL -> registered, by user 12 (Rahul), 'Complaint created'
```

### 3:30 Authority assigns (1 minute, Person A)
1. Tap the **Logout** icon (top right), and log in as **hod.cse@rvce.edu.in**.
2. Open **#65**, tap **Assign Staff**, choose **Ramesh Electrician**, and enter the remark `Please check today`. Tap **Assign**.

Person B:
```sql
SELECT staff_id, assigned_by, is_active FROM assignment WHERE complaint_id = 65;
-- 3, 2, 1
SELECT old_status, new_status, changed_by, remarks
FROM status_history WHERE complaint_id = 65;
-- registered -> assigned, by user 2 (the HOD, not the reporter)
```
Say: "The app called the `assign_complaint` procedure, which checks that the target is active maintenance staff and does everything in one transaction."

### 4:30 Staff works on it (1 minute, Person A)
1. Log out, and log in as **ramesh.m@rvce.edu.in**. Open **#65**.
2. Tap **Update Status & Completion Photo**, choose **In Progress**, add the remark `On my way`, and tap **Update**.
3. Tap the same button again, choose **Resolved**, add the remark `Tightened the wiring`, optionally attach a photo, and tap **Update**.

### 5:30 Reporter closes it (1 minute, Person A)
1. Log out, and log in as **rahul.k@rvce.edu.in**. Open **#65**.
2. Tap **Review Resolution & Provide Feedback**, give 5 stars, add a comment, choose **Accept & Close (Satisfied)**, and tap **Accept & Close**.
3. Scroll to **Lifecycle Audit Trail** and show the five rows.

Person B:
```sql
SELECT status, created_at, closed_at FROM complaint WHERE complaint_id = 65;
-- closed, with closed_at set by a trigger, not by the application
SELECT rating, comment FROM feedback WHERE complaint_id = 65;
```

### 6:30 The rules can't be bypassed (1.5 minutes, Person B)
**Trigger, Window 1 (even root can't skip a step):**
```sql
SELECT status FROM complaint WHERE complaint_id = 54;   -- registered
UPDATE complaint SET status = 'resolved' WHERE complaint_id = 54;
-- ERROR 1644 (45000): Invalid transition from registered to resolved
```

**Rollback, Window 1:**
```sql
SELECT COUNT(*) FROM assignment WHERE complaint_id = 54;   -- 0
CALL assign_complaint(54, 12, 1, 'Assigning to a student');
-- ERROR 1644 (45000): User is not maintenance staff, role is: student
SELECT COUNT(*) FROM assignment WHERE complaint_id = 54;   -- still 0
```

**Least privilege, Window 2 (app_user):**
```sql
UPDATE complaint SET priority = 'low' WHERE complaint_id = 54;
-- ERROR 1142 (42000): UPDATE command denied to user 'app_user'@'localhost' for table 'complaint'
UPDATE users SET role_id = 5 WHERE user_id = 12;
-- ERROR 1143 (42000): UPDATE command denied ... for column 'role_id' in table 'users'
DELETE FROM status_history WHERE complaint_id = 54;
-- ERROR 1142 (42000): DELETE command denied ...
CALL update_complaint_priority(54, 'medium', 1);        -- works
SELECT priority FROM complaint WHERE complaint_id = 54; -- medium
```
Say: "The same account can't update the table directly, but it can call the procedure, because the procedure runs with its definer's rights. So if the API were compromised, it still couldn't skip the rules."

### 8:00 Escalation (1 minute, Person B, Window 1)
```sql
SHOW VARIABLES LIKE 'event_scheduler';   -- ON
SELECT event_name, status, interval_value, interval_field
FROM information_schema.events WHERE event_schema = 'campus_complaint_db';
SELECT * FROM escalation_policy;         -- high 48, medium 96, low 168

SELECT c.complaint_id, c.priority, c.status, c.escalation_level,
       TIMESTAMPDIFF(HOUR, c.created_at, NOW()) AS age_hours,
       ep.max_hours * (c.escalation_level + 1) AS limit_hours
FROM complaint c JOIN escalation_policy ep ON c.priority = ep.priority
WHERE c.status NOT IN ('resolved', 'closed')
  AND TIMESTAMPDIFF(HOUR, c.created_at, NOW()) > ep.max_hours * (c.escalation_level + 1);
-- 3 overdue complaints on a fresh reset: #60, #61 and #62 (high, 72 hours, limit 48)
-- Empty once the event has run, because their limit is then 96 hours

CALL run_escalation_check();

SELECT el.complaint_id, el.level, u.name AS escalated_to
FROM escalation_log el JOIN users u ON el.escalated_to = u.user_id;
SELECT complaint_id, escalation_level FROM complaint WHERE complaint_id = 60;  -- level 1
```
Run the `escalation_log` query either way. **The event runs every 30 minutes, so if you reset 30 minutes before the demo it has probably already escalated these three.** The overdue query is then empty and the CALL adds nothing, so simply show the three `escalation_log` rows. Calling it again changes nothing, which is correct: their next limit is 96 hours (see Q19).

Person A then logs in as the HOD and opens the **Notifications** bell, which shows one Level 1 notification each for #60, #61 and #62. The API checks for new escalations every 60 seconds, so give it up to a minute.

### 9:00 Analytics and indexes (45 seconds)
Person A, as HOD: tap the **Analytics & Reports** icon. Scroll through complaints by building and room, average resolution time, staff workload, recurring faults and the escalated count.

Person B, Window 1:
```sql
EXPLAIN SELECT * FROM complaint
IGNORE INDEX (idx_complaint_status, idx_complaint_priority, idx_complaint_status_priority_created)
WHERE status = 'assigned' AND priority = 'high' ORDER BY created_at;
-- type ALL, about 64 rows, Using filesort

EXPLAIN SELECT * FROM complaint
WHERE status = 'assigned' AND priority = 'high' ORDER BY created_at;
-- type ref, key idx_complaint_status_priority_created, about 7 rows, no filesort
```

### 9:45 Close (15 seconds, Person A)
> "To summarise: 3NF schema, rules enforced in the database, least privilege proven live, and honest test results. We're happy to go deeper on anything."

**If you run short of time,** cut the staff step (4:30) by stating what it does, and keep the rule demonstrations at 6:30, which show the most DBMS content.

---

## 3. Likely Viva Questions

### Normalization and schema

**Q1. Why is your schema in 3NF?**
1NF: all values are atomic and repeating groups (photos, assets, status changes) moved out. 2NF: check every candidate key for partial dependencies. For example, a room number identifies a room only together with its floor. 3NF: no non-key attribute depends on another non-key attribute. For example, `complaint` stores `room_id` but not floor or building, because those depend on `room_id`, not on `complaint_id`.

**Q2. Give the functional dependencies for one example.**
Starting from one flat complaint record: `complaint_id -> description, priority, status, reporter_id, room_id, asset_id, category_id`. `reporter_id -> name, email, identifier, role_id`. `room_id -> floor_id, room_no, name, type`. `floor_id -> building_id, floor_no`. `building_id -> name, total_floors`. The chain `complaint_id -> room_id -> floor_id -> building_id` is what would be a transitive dependency if they were kept in one table, so each became its own table.

**Q3. Show a transitive dependency you removed.**
`user_id -> role_id -> role_name`. If `users` stored the role name, it would depend on the user only through the role. So `role` is a separate table, and renaming a role changes one row.

**Q4. Why does each table exist?**
| Table | Why it's separate |
|---|---|
| `building`, `floor`, `room` | Campus hierarchy. Each fact is stored once and exists without any complaints |
| `asset` | One room has many assets; needed for recurring faults per asset |
| `role`, `complaint_category` | Lookup tables that remove repeated strings |
| `users` | One identity for all five roles |
| `faculty` | Attributes only faculty have (designation, staffroom), so other users have no NULLs |
| `device_token` | One user can have many devices (avoids a repeating group in `users`) |
| `complaint` | The core entity |
| `assignment` | Many over time per complaint; keeps reassignment history, with `is_active` for the current one |
| `status_history` | One row per change: the audit trail |
| `feedback` | Optional and only exists after resolution, so no NULLs in `complaint` |
| `escalation_policy` | Limits are data, so they can change without code |
| `escalation_log` | One row per escalation level reached |
| `audit_log` | System-wide record of who did what |

**Q5. Aren't `complaint.status` and `escalation_level` redundant?**
Yes, in a sense. Both could be derived from `status_history` and `escalation_log`. This doesn't break 3NF, since each still depends only on the primary key, but it is deliberate stored derived data. We keep them for fast, indexed lookups, and triggers and procedures keep them in step. `building.total_floors` is similar, and is not kept in sync automatically.

**Q6. Is the schema in BCNF?**
The design targets 3NF. A BCNF claim would require checking every nontrivial dependency against the candidate keys, including dependencies involving optional asset references.

**Q7. Why surrogate keys rather than natural keys?**
Natural keys such as email or room number can change, and would be copied into every referencing table. Surrogates are stable and compact. The natural candidates are still enforced with UNIQUE constraints.

**Q8. Explain your ON DELETE rules.**
RESTRICT on `complaint.reporter_id` and `room_id`: you can't delete a user or room with complaint history. CASCADE on complaint to `assignment`, `status_history` and `feedback`: they mean nothing without the complaint. SET NULL on `complaint.asset_id` and `room.incharge_id`: the complaint or room should survive if the optional link goes away.

### Triggers and procedures

**Q9. What's the difference between a trigger and a procedure?**
A procedure runs when something calls it, takes parameters, and can manage a transaction. A trigger fires automatically on INSERT, UPDATE or DELETE for each row, can't be skipped by the caller, and can't commit. We use procedures for whole operations, and triggers for rules that must always hold.

**Q10. Why is transition validation a trigger and not in a procedure or the API?**
Because it must hold however the row is changed. If it were in the API or a procedure, a direct UPDATE could skip it. As a BEFORE UPDATE trigger, even root gets `Invalid transition from registered to resolved`. We demonstrate that live.

**Q11. How can app_user update complaints without UPDATE privilege?**
Stored procedures default to `SQL SECURITY DEFINER`, so they run with the rights of the account that created them (root), not the caller. `app_user` only has EXECUTE on them. Triggers also run with definer rights, which is how they can write to `status_history`, although `app_user` can't INSERT there. So the only way for the application to change a complaint is through a procedure, which enforces the rules.

**Q12. What privileges does app_user have?**
SELECT on the database; INSERT on `users`, `complaint`, `audit_log`, `device_token`, `room`, `asset`; column-level UPDATE on `users(status)`, `asset(working_status)`, `device_token(platform, updated_at)`; DELETE on `device_token` only; EXECUTE on the five procedures. It is also restricted to `localhost`. It can read `users.password_hash`, because login needs that.

**Q13. A trigger can't know who the app user is. How does `status_history` record the right person?**
Every request uses the same MySQL account, so `CURRENT_USER()` doesn't help. The procedures set session variables `@actor_user_id` and `@status_remarks` before the UPDATE, and the trigger reads them with `COALESCE`, falling back to the reporter for a direct UPDATE. The procedure clears them afterwards, and the connection pool resets sessions too. We found and fixed this during an audit: assignments used to be logged against the reporter.

**Q14. List your six triggers.**
`trg_complaint_after_insert`: first history row. `trg_complaint_before_update`: validates transitions, sets `closed_at`. `trg_complaint_after_update`: writes history. `trg_complaint_validate_asset`: asset must be in that room. `trg_complaint_mark_asset_faulty`: sets the asset to faulty. `trg_complaint_restore_asset`: back to working when no other open complaints remain.

**Q15. Which transitions are valid?**
registered to assigned; assigned to in_progress; in_progress to resolved or assigned (reassignment); resolved to closed or reopened; reopened to assigned. Closed is final. Reassigning a complaint that's already `assigned` changes no status, so the procedure writes that history row itself.

### Event and escalation

**Q16. What's the escalation formula?**
A complaint not yet resolved or closed escalates when `TIMESTAMPDIFF(HOUR, created_at, NOW()) > max_hours * (escalation_level + 1)`, and that level isn't in `escalation_log` already. With high = 48 hours: level 1 at 49 completed hours, level 2 at 97 and level 3 at 145, subject to the next scheduler run.

**Q17. How does the event work?**
`evt_escalation_check` runs every 30 minutes and calls `run_escalation_check()`. It needs `event_scheduler = ON`, which `start_all.ps1` checks and sets with `SET PERSIST`, so it survives a restart. The procedure uses a cursor over overdue complaints, and for each one raises the level and writes to `escalation_log`, `status_history` and `audit_log`, all inside one transaction.

**Q18. Who does it escalate to?**
The active authority named in `building.authority_id`. If that's empty or inactive, any active authority, then any admin. The schema has no department table, so "department authority" is modelled as the authority responsible for a building. The seed has one HOD. We tested a second authority in a test, but the demo data has only one.

**Q19. Can one complaint escalate several times?**
Yes. Each run raises a complaint by at most one level, then re-evaluates against the next limit. A complaint 360 hours old with a 96-hour limit reaches level 1, then level 2, then level 3 across three runs. With the event that takes up to 90 minutes. A complaint at 72 hours (limit 48, next limit 96) correctly stops at level 1.

This is why we changed the seed. Open complaints used to be seeded up to 15 days old, so the event kept raising them, up to level 6, and flooded the HOD with notifications. Now open complaints are hours old, apart from three deliberately overdue ones.

**Q20. How do notifications reach people when the event runs inside MySQL?**
MySQL can't call FCM. The API has a background task that checks `escalation_log` every 60 seconds and creates a notification for any row not yet recorded in `notification_log`. Storing `escalation_id` there is what stops duplicates.

**Q21. How would you show the event really runs, without waiting?**
Temporarily speed it up, then restore it:
```sql
ALTER EVENT evt_escalation_check ON SCHEDULE EVERY 5 SECOND;
-- wait a few seconds, then check escalation_log and last_executed
ALTER EVENT evt_escalation_check ON SCHEDULE EVERY 30 MINUTE;
```
We tried this on the older seed, which had many overdue complaints: a 3-second interval produced 18 escalation rows and the API created exactly 18 notifications. Note that `ALTER EVENT` restarts the schedule, which fires one more run immediately. With the current seed, don't expect many rows: it stops at the three overdue complaints. We also watched the real 30-minute schedule on the current seed: the first run escalated the 3 overdue complaints and gave 3 notifications, and the run 30 minutes later added nothing. Run `.\reset_demo.ps1` afterwards to return to clean data.

### Transactions and indexes

**Q22. Show a transaction with rollback.**
`assign_complaint` deactivates the old assignment, inserts the new one, updates the status and writes the audit log, between `START TRANSACTION` and `COMMIT`. A `DECLARE EXIT HANDLER FOR SQLEXCEPTION` does `ROLLBACK` then `RESIGNAL`. So on any failure nothing is left half done, and the caller still gets the error. The automated test `test_assign_complaint_rollback_leaves_state_unchanged` checks this.

**Q23. How does this meet ACID?**
Atomicity: the handler and ROLLBACK. Consistency: foreign keys, CHECKs, ENUMs and triggers. Isolation: InnoDB's default REPEATABLE READ, plus `SELECT ... FOR UPDATE`, so two people can't assign the same complaint at once. Durability: InnoDB's redo log.

**Q24. What isn't covered by a transaction?**
Anything crossing systems. MySQL, MongoDB and the photo file have no shared transaction. For example, a photo can be stored while its MongoDB metadata write fails. That's why MySQL is the record of truth, and why MongoDB failures are caught rather than undoing a committed complaint.

**Q25. Which indexes did you add and why?**
27 named indexes on the columns used for filters and joins. The key one is the composite `complaint(status, priority, created_at)`. On `WHERE status='assigned' AND priority='high' ORDER BY created_at`, EXPLAIN shows about 7 rows with no filesort, against about 64 rows and a filesort without it.

**Q26. Why does column order in that composite index matter?**
The leftmost prefix rule. Equality columns first (status, priority) narrow the search, and `created_at` last means the matching entries are already sorted. In the other order, it couldn't be used for equality on status and priority.

**Q27. Are any indexes unnecessary?**
Honestly, yes. `idx_complaint_status` is covered by the composite index's leftmost column, and a low-cardinality one like `idx_assignment_is_active` isn't very selective. With this little data the benefits are modest anyway. Every index also slows writes. We would review these using real query statistics.

### MySQL and MongoDB

**Q28. Why two databases?**
MySQL holds data that needs integrity, joins and transactions: complaints, users, assignments. MongoDB holds append-heavy or variably shaped data that's useful but not critical: activity logs, photo metadata, notifications, NLP results. If MongoDB is down the workflow still runs; a test simulates this. Notifications can't be listed until it returns.

**Q29. Why not put everything in one?**
MySQL could do it, and honestly for this data size a single database would be simpler. MongoDB suits schema-free logs, and the synopsis asks for both, so we used it where it fits rather than forcing complaints into it. Complaints in MongoDB would lose foreign keys, triggers and multi-row transactions.

**Q30. Where are photos stored?**
On the server's disk in `backend/uploads/`, under random UUID names, with metadata in MongoDB. There's also a local JSON index as a fallback. They are served only by `GET /uploads/{filename}`, which requires a token and access to that complaint. The audit found that they used to be public, and we fixed it.

### Security

**Q31. How do you prevent SQL injection?**
All values go through parameterized queries with `%s` placeholders or `callproc`, so input is never treated as SQL. Our procedures have no dynamic SQL. The one f-string with SQL is in `seed.py`, using a fixed list of table names with no user input. Tests send injection payloads and check that the text is stored literally and the tables survive.

**Q32. Explain your RBAC.**
Five roles. `RoleChecker` guards endpoints by role (for example, `/analytics` for authority and admin). Role alone isn't enough for ownership, so `can_access_complaint` checks per-record access: students see their own, staff see what's assigned to them, faculty see their own plus rooms they're in charge of. The role is read from MySQL on each request, not trusted from the token, so changes and deactivations take effect immediately.

**Q33. How does JWT work here, and what are its limits?**
At login the server signs a token with HS256 and a secret from `.env`, valid for 24 hours. The client sends it as a Bearer header, and the server verifies the signature, expiry and algorithm. The API refuses to start with a missing or placeholder secret. There's no revocation list, but since we check the user in MySQL on each request, deactivating an account blocks it right away. The demo uses HTTP, so tokens aren't encrypted in transit: production needs HTTPS.

**Q34. How are passwords stored?**
bcrypt through passlib, which is salted with cost factor 12. Hashes can't be reversed, and the salt means equal passwords have different hashes. Failed logins are limited to 5 per minute per client and email, kept in memory, so the count resets if the API restarts.

**Q35. What did your security audit find?**
Before fixing: anyone could register as admin, any student could change any complaint's status, photos were public, and about 10 denied requests would exhaust the connection pool and take down the API. All are fixed, with regression tests in `tests/test_audit_fixes.py`. Being open about this shows the value of testing attacks rather than only normal use.

### NLP

**Q36. What does the NLP do?**
The category pipeline strips numbered locations and preserves negations. It combines word and character TF-IDF. A calibrated linear SVM earned the highest mean macro F1 across five folds (86.89%). Below 60% confidence, the reporter must confirm or choose a category. A separate TF-IDF + Logistic Regression model suggests priority, with safety rules that can raise it to high but never lower it. rapidfuzz matches room and asset names. All are suggestions the user can change, and `NLP_ENABLED=false` turns them off.

**Q37. How accurate is it, honestly?**
On the original 83 test rows, category accuracy rose from 69/83 to 76/83. On the separate 30-row benchmark, category scored 93.3%, priority 63.3%, room 66.7% and asset 93.3%. The priority figure did **not** improve when we added the classifier: it stayed 63.3%. High recall rose to 8/8 and medium to 9/11, but low fell to 2/11, so it tends to rate things as too urgent. On a held-out split of its own training file it scored 80.0%, against 41.7% for keywords, but one author wrote both parts, so that's optimistic. Thirty rows is too few for firm conclusions, since one row is 3.3 points.

**Q38. Why not keep tuning until the number is higher?**
Then the hold-out stops being an independent test, and we would be reporting a fake improvement. In fact, that's what the old 96.7% priority figure on the development set was: it dropped to 63.3% with a model not tuned to that file.

**Q39. Is the training data real?**
No. It's all synthetic: the category data includes 415 original examples and 76 extra training examples, and the priority data was written from a labelling policy with AI assistance. Real complaints would be the most valuable improvement. Also, the hold-out room and asset rows use exact names from the seed data, so those scores don't tell you how it handles vague wording like "the lab upstairs".

### Limitations and future work

**Q40. What are the main limitations and what would you do next?**
- **Not yet proven on a phone:** see section 4 for the current state of the APK and FCM.
- **Security:** HTTP only; no email verification, so anyone can self-register as faculty; new faculty get no `faculty` row, so no staffroom.
- **Scale:** one API process; the rate limit is in memory; the pool has 10 connections; lists are capped at 100 rows with no paging.
- **Data model:** no department entity; `feedback` keeps one row per complaint, so a later review overwrites an earlier one (the status history remarks retain it).
- **Next steps:** HTTPS, cloud photo storage, real training data, department modelling, and pagination.

---

## 4. Things Not to Claim

| Don't say | Say instead |
|---|---|
| "Push notifications work on phones" | "The FCM code path is implemented and tested with a mocked client. It needs a Firebase project to deliver real pushes." (Update this if your team completes the README steps.) |
| "The app runs on Android" (until you've built it) | "Tested with widget tests and as a web build against the live API." Change this once you have run the APK on a phone. |
| "The NLP is 93% accurate" | Give each figure separately. Priority is 63.3%. |
| "The priority classifier improved accuracy" | "It helped on our split, but the independent hold-out stayed at 63.3%, with a different error pattern." |
| "The training data is real complaints" | "All training data is synthetic." |
| "Fully secure" or "production ready" | "We tested specific attacks and fixed what we found. It's a course project on HTTP." |
| "Passwords can't be cracked" | "They're salted bcrypt hashes, which makes cracking slow." |
| "The system is in 5NF" | "We designed for 3NF and documented the dependencies and trade-offs." |
| "No redundancy at all" | "`status` and `escalation_level` are deliberately stored derived values." |
| "Escalates to the department HOD" | "To the authority responsible for the building. There's no department table." |
| "Logs every API request" | "Logs key actions." |
| "Scales to thousands of users" | "It hasn't been load tested." |
| "Works with Docker" | "The Docker option hasn't been tested. We run MySQL and MongoDB locally." |
| "We wrote all of this ourselves" (if AI helped) | Follow your course's rules on disclosing AI assistance, and make sure each of you can explain every part. |

**Rehearse saying:** "We tested that, and here's the honest result." Examiners usually respond better to a limitation you raise yourself than to one they find.
