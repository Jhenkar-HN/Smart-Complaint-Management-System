# Task: make a reel-style animated video that explains my project

Build and RENDER a vertical animated explainer video (a real .mp4, not just code or a storyboard).

Project: **Smart Campus Resource & Complaint Management System** (app name "Smart Campus"), our DBMS course project at RV College of Engineering.
Repo: https://github.com/Jhenkar-HN/Smart-Complaint-Management-System

## Save my token budget
- The facts below were checked against the repo. Treat them as the source of truth. Do not explore the whole repo; open a file only if something you need is missing here.
- Do not install or run MySQL, MongoDB, the backend or Flutter. Recreate the app screens as animated mockups.
- Follow this storyboard. Do not propose alternatives or ask me questions.
- Render one still per scene, check them once for overlaps, cut-off or tiny text, fix, then render the final video once.
- Keep your final reply under 10 lines.

## Format
- 1080x1920, 30 fps, about 78 seconds, H.264 MP4.
- Use Remotion (React). If it cannot be installed, animate in HTML/CSS/JS, capture frame by frame with Playwright and stitch with ffmpeg.
- Instagram safe zones: nothing important in the top 220 px, bottom 420 px or right 120 px.
- It must make sense with the sound off: big captions (at least 52 px), one idea each, about 8 words max. Labels at least 32 px.

## Look and feel
- Dark navy background (#0B1220), app blue #1E3A8A, teal #0D9488, red for HIGH priority, green for success.
- Modern flat motion graphics: springy cards, glowing data packets on lines, zoom transitions, typing effect, stamp effects. Something changes every 2 seconds. No static slides, no walls of text.
- Simple avatars and icons drawn in SVG (no emoji, stock images or brand logos).
- Signature layout: split screen. TOP = "WHAT YOU SEE" (zoomed phone screen, cropped to the part that matters). BOTTOM = "BEHIND THE SCENES" (App → FastAPI → MySQL / MongoDB). Every tap sends a glowing packet down, and the reply travels back up.
- The hero is one ticket, **Complaint #65**. A tracker stays visible: Registered → Assigned → In Progress → Resolved → Closed.

## Storyboard

**1. Hook (0–3 s).** A classroom projector throws sparks; the screen shakes. Caption: "Projector sparking in class. Who do you tell?"

**2. Intro (3–7 s).** "Smart Campus" title. Five avatars pop in: Student, Faculty, Maintenance Staff, HOD (Authority), Admin. Caption: "One app. Five roles. Every step recorded."

**3. Student reports (7–16 s).** Rahul logs in (chips: bcrypt password check → JWT token). Screen "Register New Complaint": he types "Sparks coming from the projector in Classroom 101" and taps "AI Detect".

**4. Inside the AI (16–23 s, full screen).** The sentence breaks into words that flow through three lanes:
- TF-IDF + linear SVM → Category: equipment, 72%
- Safety rule spots "Sparks" → Priority: HIGH
- RapidFuzz text matching → Room: Classroom 101, Asset: Projector

Small note: "Below 60% confidence, you confirm the category." The result is saved in MongoDB `nlp_results`.

**5. Submit (23–35 s).** Rahul picks building, floor, room and asset, adds a photo, submits.
`POST /complaints` → FastAPI checks the JWT, reads his role from MySQL, validates input → INSERT into `complaint`.
Triggers fire like dominoes: asset belongs to this room? → `status_history` row "registered" → asset marked "faulty".
Then the photo: file goes to the server's uploads folder, its details to MongoDB `attachment_metadata`. The action is logged in `activity_logs`.
The reply travels back: "Complaint #65 registered successfully!"

**6. HOD assigns (35–44 s).** Dr. Rajesh Kumar, screen "Campus Authority / Escalations Overview", sees #65 marked HIGH and assigns Ramesh.
Show `CALL assign_complaint()` as a transaction box: lock the row → check Ramesh is active maintenance staff → insert into `assignment` → status "assigned" → `status_history` + `audit_log` → COMMIT.
Bells ring for Ramesh and Rahul (`notification_log`).
Quick gag: a direct UPDATE bounces off a padlock: "The app cannot edit complaints directly. Only stored procedures can."

**7. Staff fixes it (44–50 s).** Ramesh, screen "Assigned Maintenance Tasks View": In Progress → repairs the projector → Resolved, with a completion photo. `CALL update_complaint_status()`. An illegal jump "registered → closed" gets stamped REJECTED by a trigger.

**8. Student closes it (50–56 s).** Rahul gives 5 stars and taps "Accept & Close". `CALL close_complaint()`: `feedback` row → status "closed" → trigger sets the projector back to "working" (if it has no other open complaint). Small branch: "Reject & Reopen" loops back to the HOD.

**9. What if nobody acts? (56–62 s).** A different ticket ages on a fast clock. A MySQL event runs every 30 minutes: High after 48 h, Medium 96 h, Low 168 h. Escalation level goes up, a row is added to `escalation_log`, the API checks that table every 60 s, and the HOD's bell rings.

**10. Where the data lives (62–70 s, full screen).**
Left, MySQL: "Source of truth. 16 tables in 3NF." Show #65's rows filling in: `complaint`, `assignment`, `status_history` (5 rows: registered, assigned, in_progress, resolved, closed), `feedback`, `audit_log`, `asset`. Draw the foreign-key lines.
Right, MongoDB: `activity_logs`, `attachment_metadata`, `notification_log`, `nlp_results`, with one sample document:
`{"action":"CREATE_COMPLAINT","entity":"complaint","entity_id":65,"details":{"category":"equipment","priority":"high"}}`

**11. Faculty and Admin (70–74 s).** Dr. Priya Sharma (Faculty) files complaints and also sees those for labs she is in charge of. Admin manages users, rooms and assets. HOD and Admin dashboard: complaints per building and room, resolution time, staff workload, recurring faults. Use unlabelled chart bars; do not invent numbers.

**12. End card (74–78 s).** "From complaint to closed. Every step tracked."
Flutter · FastAPI · MySQL · MongoDB · scikit-learn
"Jhenkar H N & Likhith | RVCE CSE | DBMS Project | Guide: Prof. Nischitha S K"

## Accuracy rules (our teacher may question anything shown)
- Notifications are an in-app list with a bell. Do not show phone push pop-ups.
- Filing a complaint does not notify the HOD; it appears in the HOD's list.
- The AI only suggests. Category and priority are pre-filled and editable; room and asset are hints and the user picks them.
- Do not claim overall AI accuracy, cloud hosting or real-time sockets.
- Do not invent tables, endpoints or features. The people named (except the team and guide) are demo data.

## Sound
Generate soft effects in code (tap, whoosh, ping, stamp). No downloaded audio and no voiceover; I will add music in Instagram.

## Deliverables
1. `out/smart-campus-reel.mp4`
2. `out/cover.png` (thumbnail taken from the hook)
3. `out/voiceover.txt` (short timed script in simple English, in case I record one)
4. An Instagram caption with hashtags
