-- Smart Campus Resource & Complaint Management System
-- SQL Views for reporting and analytics

USE campus_complaint_db;

-- View 1: Open complaints by building
CREATE OR REPLACE VIEW open_complaints_by_building AS
SELECT
    b.building_id,
    b.name AS building_name,
    COUNT(c.complaint_id) AS open_complaint_count,
    SUM(CASE WHEN c.priority = 'high' THEN 1 ELSE 0 END) AS high_priority_count,
    SUM(CASE WHEN c.priority = 'medium' THEN 1 ELSE 0 END) AS medium_priority_count,
    SUM(CASE WHEN c.priority = 'low' THEN 1 ELSE 0 END) AS low_priority_count
FROM building b
LEFT JOIN floor f ON b.building_id = f.building_id
LEFT JOIN room r ON f.floor_id = r.floor_id
LEFT JOIN complaint c ON r.room_id = c.room_id
    AND c.status NOT IN ('closed', 'resolved')
GROUP BY b.building_id, b.name;

-- View 2: Staff workload (active assignments per staff)
CREATE OR REPLACE VIEW staff_workload AS
SELECT
    u.user_id,
    u.name AS staff_name,
    u.email,
    COUNT(DISTINCT CASE WHEN c.status IN ('assigned', 'in_progress') THEN a.complaint_id END) AS active_complaints,
    COUNT(DISTINCT CASE WHEN c.status = 'resolved' THEN a.complaint_id END) AS resolved_complaints,
    COUNT(DISTINCT CASE WHEN c.status = 'closed' THEN a.complaint_id END) AS closed_complaints,
    AVG(CASE
        WHEN c.closed_at IS NOT NULL THEN
            TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)
        END) AS avg_resolution_hours
FROM users u
JOIN role r ON u.role_id = r.role_id
LEFT JOIN assignment a ON u.user_id = a.staff_id AND a.is_active = TRUE
LEFT JOIN complaint c ON a.complaint_id = c.complaint_id
WHERE r.role_name = 'maintenance_staff' AND u.status = 'active'
GROUP BY u.user_id, u.name, u.email;

-- View 3: Recurring faults per asset (assets with 3+ complaints)
CREATE OR REPLACE VIEW recurring_faults_per_asset AS
SELECT
    a.asset_id,
    a.name AS asset_name,
    a.category AS asset_category,
    r.name AS room_name,
    r.room_no,
    b.name AS building_name,
    COUNT(c.complaint_id) AS complaint_count,
    MAX(c.created_at) AS last_complaint_date,
    SUM(CASE WHEN c.status NOT IN ('closed') THEN 1 ELSE 0 END) AS open_complaint_count
FROM asset a
JOIN room r ON a.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
JOIN complaint c ON a.asset_id = c.asset_id
GROUP BY a.asset_id, a.name, a.category, r.name, r.room_no, b.name
HAVING COUNT(c.complaint_id) >= 3
ORDER BY complaint_count DESC;

-- View 4: Average resolution time by building
CREATE OR REPLACE VIEW avg_resolution_time_by_building AS
SELECT
    b.building_id,
    b.name AS building_name,
    COUNT(c.complaint_id) AS total_complaints,
    COUNT(CASE WHEN c.closed_at IS NOT NULL THEN 1 END) AS closed_complaints,
    AVG(CASE
        WHEN c.closed_at IS NOT NULL THEN
            TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)
        END) AS avg_resolution_hours,
    MIN(CASE
        WHEN c.closed_at IS NOT NULL THEN
            TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)
        END) AS min_resolution_hours,
    MAX(CASE
        WHEN c.closed_at IS NOT NULL THEN
            TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)
        END) AS max_resolution_hours
FROM building b
LEFT JOIN floor f ON b.building_id = f.building_id
LEFT JOIN room r ON f.floor_id = r.floor_id
LEFT JOIN complaint c ON r.room_id = c.room_id
GROUP BY b.building_id, b.name;

-- View 5: Average resolution time by category
CREATE OR REPLACE VIEW avg_resolution_time_by_category AS
SELECT
    cc.category_id,
    cc.name AS category_name,
    COUNT(c.complaint_id) AS total_complaints,
    COUNT(CASE WHEN c.closed_at IS NOT NULL THEN 1 END) AS closed_complaints,
    AVG(CASE
        WHEN c.closed_at IS NOT NULL THEN
            TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)
        END) AS avg_resolution_hours,
    AVG(CASE
        WHEN c.status NOT IN ('closed', 'resolved') THEN
            TIMESTAMPDIFF(HOUR, c.created_at, NOW())
        END) AS avg_open_age_hours
FROM complaint_category cc
LEFT JOIN complaint c ON cc.category_id = c.category_id
GROUP BY cc.category_id, cc.name;

-- View 6: Escalated complaints
CREATE OR REPLACE VIEW escalated_complaints AS
SELECT
    c.complaint_id,
    c.description,
    c.priority,
    c.status,
    c.escalation_level,
    c.created_at,
    TIMESTAMPDIFF(HOUR, c.created_at, NOW()) AS age_hours,
    u_reporter.name AS reporter_name,
    r.name AS room_name,
    b.name AS building_name,
    MAX(el.escalated_at) AS last_escalation_time,
    u_authority.name AS escalated_to_name
FROM complaint c
JOIN users u_reporter ON c.reporter_id = u_reporter.user_id
JOIN room r ON c.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
LEFT JOIN escalation_log el ON c.complaint_id = el.complaint_id
LEFT JOIN users u_authority ON el.escalated_to = u_authority.user_id
WHERE c.escalation_level > 0
GROUP BY c.complaint_id, c.description, c.priority, c.status, c.escalation_level,
         c.created_at, u_reporter.name, r.name, b.name, u_authority.name
ORDER BY c.escalation_level DESC, c.created_at ASC;

-- View 8: Complaints per room (rooms that have at least one complaint)
CREATE OR REPLACE VIEW complaints_per_room AS
SELECT
    r.room_id,
    r.room_no,
    r.name AS room_name,
    b.name AS building_name,
    COUNT(c.complaint_id) AS total_complaints,
    SUM(CASE WHEN c.status <> 'closed' THEN 1 ELSE 0 END) AS open_complaints,
    AVG(CASE
        WHEN c.closed_at IS NOT NULL THEN
            TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)
        END) AS avg_resolution_hours
FROM room r
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
JOIN complaint c ON r.room_id = c.room_id
GROUP BY r.room_id, r.room_no, r.name, b.name
ORDER BY total_complaints DESC;

-- View 7: Comprehensive complaint detail view (for API)
CREATE OR REPLACE VIEW complaint_detail_v AS
SELECT
    c.complaint_id,
    c.description,
    c.priority,
    c.status,
    c.escalation_level,
    c.created_at,
    c.updated_at,
    c.closed_at,
    TIMESTAMPDIFF(HOUR, c.created_at, COALESCE(c.closed_at, NOW())) AS age_hours,
    -- Reporter info
    u_reporter.user_id AS reporter_id,
    u_reporter.name AS reporter_name,
    u_reporter.email AS reporter_email,
    u_reporter.identifier AS reporter_identifier,
    -- Room info
    r.room_id,
    r.room_no,
    r.name AS room_name,
    r.type AS room_type,
    r.incharge_id,
    f.floor_no,
    b.building_id,
    b.name AS building_name,
    -- Asset info (if any)
    a.asset_id,
    a.name AS asset_name,
    a.category AS asset_category,
    a.working_status AS asset_status,
    -- Category info
    cc.category_id,
    cc.name AS category_name,
    -- Assignment info (current active assignment)
    asn.assignment_id,
    u_staff.user_id AS staff_id,
    u_staff.name AS staff_name,
    u_staff.email AS staff_email,
    asn.assigned_at,
    asn.remarks AS assignment_remarks,
    -- Feedback info
    fb.feedback_id,
    fb.rating,
    fb.comment AS feedback_comment,
    fb.given_at AS feedback_given_at
FROM complaint c
JOIN users u_reporter ON c.reporter_id = u_reporter.user_id
JOIN room r ON c.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
JOIN complaint_category cc ON c.category_id = cc.category_id
LEFT JOIN asset a ON c.asset_id = a.asset_id
LEFT JOIN assignment asn ON c.complaint_id = asn.complaint_id AND asn.is_active = TRUE
LEFT JOIN users u_staff ON asn.staff_id = u_staff.user_id
LEFT JOIN feedback fb ON c.complaint_id = fb.complaint_id;
