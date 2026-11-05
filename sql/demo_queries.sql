-- Smart Campus Resource & Complaint Management System
-- Demo Queries for Viva Demonstration
-- Demonstrates: DDL, DML, JOINs, GROUP BY/HAVING, Subqueries, Views, Procedures, Triggers, Transactions

USE campus_complaint_db;

-- =============================================================================
-- SECTION 1: DDL (Data Definition Language) - Already demonstrated in schema.sql
-- =============================================================================
SHOW TABLES;
DESCRIBE complaint;
DESCRIBE users;
SHOW CREATE TABLE complaint;

-- =============================================================================
-- SECTION 2: DML (Data Manipulation Language) - Basic Queries
-- =============================================================================

-- Query 1: Retrieve all active students
SELECT user_id, name, email, identifier
FROM users u
JOIN role r ON u.role_id = r.role_id
WHERE r.role_name = 'student' AND u.status = 'active';

-- Query 2: List all complaints with reporter and room information
SELECT
    c.complaint_id,
    c.description,
    c.status,
    c.priority,
    u.name AS reporter_name,
    r.name AS room_name,
    b.name AS building_name
FROM complaint c
JOIN users u ON c.reporter_id = u.user_id
JOIN room r ON c.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
ORDER BY c.created_at DESC
LIMIT 10;

-- =============================================================================
-- SECTION 3: JOIN Operations
-- =============================================================================

-- Query 3: INNER JOIN - Complaints with their assignments
SELECT
    c.complaint_id,
    c.description,
    c.status,
    u_reporter.name AS reporter,
    u_staff.name AS assigned_staff,
    a.assigned_at
FROM complaint c
INNER JOIN assignment a ON c.complaint_id = a.complaint_id AND a.is_active = TRUE
INNER JOIN users u_reporter ON c.reporter_id = u_reporter.user_id
INNER JOIN users u_staff ON a.staff_id = u_staff.user_id;

-- Query 4: LEFT JOIN - All complaints with optional feedback
SELECT
    c.complaint_id,
    c.description,
    c.status,
    f.rating,
    f.comment AS feedback_comment
FROM complaint c
LEFT JOIN feedback f ON c.complaint_id = f.complaint_id
ORDER BY c.created_at DESC
LIMIT 10;

-- Query 5: Multi-table JOIN - Complete complaint information
SELECT
    c.complaint_id,
    c.description,
    c.priority,
    c.status,
    u.name AS reporter,
    r.name AS room_name,
    b.name AS building,
    a.name AS asset_name,
    cc.name AS category,
    COALESCE(staff.name, 'Not Assigned') AS assigned_to
FROM complaint c
JOIN users u ON c.reporter_id = u.user_id
JOIN room r ON c.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
JOIN complaint_category cc ON c.category_id = cc.category_id
LEFT JOIN asset a ON c.asset_id = a.asset_id
LEFT JOIN assignment asn ON c.complaint_id = asn.complaint_id AND asn.is_active = TRUE
LEFT JOIN users staff ON asn.staff_id = staff.user_id
WHERE c.status NOT IN ('closed')
ORDER BY c.priority DESC, c.created_at ASC;

-- =============================================================================
-- SECTION 4: Aggregate Functions and GROUP BY
-- =============================================================================

-- Query 6: Count complaints by status
SELECT
    status,
    COUNT(*) AS complaint_count,
    AVG(TIMESTAMPDIFF(HOUR, created_at, NOW())) AS avg_age_hours
FROM complaint
GROUP BY status
ORDER BY complaint_count DESC;

-- Query 7: Count complaints by building and priority
SELECT
    b.name AS building_name,
    c.priority,
    COUNT(*) AS complaint_count
FROM complaint c
JOIN room r ON c.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
GROUP BY b.name, c.priority
ORDER BY b.name, c.priority;

-- Query 8: HAVING clause - Buildings with more than 5 complaints
SELECT
    b.building_id,
    b.name AS building_name,
    COUNT(c.complaint_id) AS complaint_count
FROM building b
JOIN floor f ON b.building_id = f.building_id
JOIN room r ON f.floor_id = r.floor_id
JOIN complaint c ON r.room_id = c.room_id
GROUP BY b.building_id, b.name
HAVING COUNT(c.complaint_id) > 5
ORDER BY complaint_count DESC;

-- Query 9: Staff workload summary
SELECT
    u.name AS staff_name,
    COUNT(DISTINCT a.complaint_id) AS total_assigned,
    SUM(CASE WHEN c.status IN ('assigned', 'in_progress') THEN 1 ELSE 0 END) AS active_complaints,
    SUM(CASE WHEN c.status = 'closed' THEN 1 ELSE 0 END) AS completed_complaints
FROM users u
JOIN role r ON u.role_id = r.role_id
LEFT JOIN assignment a ON u.user_id = a.staff_id
LEFT JOIN complaint c ON a.complaint_id = c.complaint_id AND a.is_active = TRUE
WHERE r.role_name = 'maintenance_staff'
GROUP BY u.user_id, u.name;

-- =============================================================================
-- SECTION 5: Subqueries
-- =============================================================================

-- Query 10: Subquery in WHERE - Find complaints older than average age
SELECT
    complaint_id,
    description,
    status,
    TIMESTAMPDIFF(HOUR, created_at, NOW()) AS age_hours
FROM complaint
WHERE TIMESTAMPDIFF(HOUR, created_at, NOW()) > (
    SELECT AVG(TIMESTAMPDIFF(HOUR, created_at, NOW()))
    FROM complaint
    WHERE status NOT IN ('closed')
)
AND status NOT IN ('closed')
ORDER BY age_hours DESC;

-- Query 11: Subquery in SELECT - Complaints with staff workload
SELECT
    c.complaint_id,
    c.description,
    c.status,
    u.name AS assigned_staff,
    (SELECT COUNT(*)
     FROM assignment a2
     JOIN complaint c2 ON a2.complaint_id = c2.complaint_id
     WHERE a2.staff_id = a.staff_id
       AND a2.is_active = TRUE
       AND c2.status IN ('assigned', 'in_progress')
    ) AS staff_active_load
FROM complaint c
JOIN assignment a ON c.complaint_id = a.complaint_id AND a.is_active = TRUE
JOIN users u ON a.staff_id = u.user_id
WHERE c.status IN ('assigned', 'in_progress')
ORDER BY staff_active_load DESC;

-- Query 12: Correlated subquery - Assets with multiple complaints
SELECT
    a.asset_id,
    a.name AS asset_name,
    r.name AS room_name,
    (SELECT COUNT(*) FROM complaint c WHERE c.asset_id = a.asset_id) AS complaint_count
FROM asset a
JOIN room r ON a.room_id = r.room_id
WHERE (SELECT COUNT(*) FROM complaint c WHERE c.asset_id = a.asset_id) >= 2
ORDER BY complaint_count DESC;

-- =============================================================================
-- SECTION 6: Views
-- =============================================================================

-- Query 13: Using the open_complaints_by_building view
SELECT * FROM open_complaints_by_building
ORDER BY open_complaint_count DESC;

-- Query 14: Using the staff_workload view
SELECT * FROM staff_workload
ORDER BY active_complaints DESC;

-- Query 15: Using the recurring_faults_per_asset view
SELECT * FROM recurring_faults_per_asset
LIMIT 5;

-- Query 16: Using the escalated_complaints view
SELECT * FROM escalated_complaints;

-- Query 17: Using the complaint_detail_v view
SELECT
    complaint_id,
    description,
    status,
    priority,
    reporter_name,
    building_name,
    room_name,
    staff_name
FROM complaint_detail_v
WHERE status = 'assigned'
LIMIT 10;

-- =============================================================================
-- SECTION 7: Stored Procedures
-- =============================================================================

-- Query 18: Call assign_complaint procedure (successful case)
-- First, find a registered complaint
SELECT complaint_id FROM complaint WHERE status = 'registered' LIMIT 1;
-- Assume complaint_id = 1 (adjust based on your data)
-- Get a staff_id and admin_id
SELECT user_id FROM users u JOIN role r ON u.role_id = r.role_id WHERE r.role_name = 'maintenance_staff' LIMIT 1;
SELECT user_id FROM users u JOIN role r ON u.role_id = r.role_id WHERE r.role_name = 'admin' LIMIT 1;

-- Example call (replace with actual IDs):
-- CALL assign_complaint(1, 3, 1, 'Assigning to available staff');

-- Verify assignment
-- SELECT * FROM assignment WHERE complaint_id = 1 ORDER BY assigned_at DESC;
-- SELECT status FROM complaint WHERE complaint_id = 1;

-- Query 19: Call assign_complaint with invalid staff (should fail and rollback)
-- Try to assign to a non-maintenance user (e.g., a student)
SELECT user_id FROM users u JOIN role r ON u.role_id = r.role_id WHERE r.role_name = 'student' LIMIT 1;
-- CALL assign_complaint(1, <student_user_id>, 1, 'This should fail');
-- Expected: Error message about invalid role

-- Query 20: Call update_complaint_status procedure
-- CALL update_complaint_status(1, 'in_progress', 3, 'Started working on the issue');
-- SELECT status FROM complaint WHERE complaint_id = 1;

-- Query 21: Call run_escalation_check procedure
CALL run_escalation_check();

-- Check escalations
SELECT * FROM escalation_log ORDER BY escalated_at DESC LIMIT 5;

-- =============================================================================
-- SECTION 8: Triggers Demonstration
-- =============================================================================

-- Query 22: Trigger - Insert complaint and verify initial status_history
-- Create a test complaint
-- Get necessary IDs
SELECT user_id FROM users WHERE identifier = '1RV21CS001';  -- Student
SELECT room_id FROM room WHERE type = 'lab' LIMIT 1;
SELECT category_id FROM complaint_category WHERE name = 'electrical';

-- INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
-- VALUES (<student_id>, <room_id>, <category_id>, 'Test: Light not working', 'medium');

-- Verify trigger created status_history entry
-- SELECT * FROM status_history WHERE complaint_id = LAST_INSERT_ID();

-- Query 23: Trigger - Invalid status transition (should fail)
-- Try to move from 'registered' directly to 'resolved' (invalid)
-- UPDATE complaint SET status = 'resolved' WHERE complaint_id = <test_complaint_id>;
-- Expected: Error SQLSTATE 45000

-- Query 24: Trigger - Valid status transitions
-- Demonstrate valid transition chain
-- registered -> assigned
-- UPDATE complaint SET status = 'assigned' WHERE complaint_id = <test_complaint_id>;
-- SELECT * FROM status_history WHERE complaint_id = <test_complaint_id> ORDER BY changed_at DESC;

-- assigned -> in_progress
-- UPDATE complaint SET status = 'in_progress' WHERE complaint_id = <test_complaint_id>;

-- in_progress -> resolved
-- UPDATE complaint SET status = 'resolved' WHERE complaint_id = <test_complaint_id>;

-- Query 25: Trigger - Asset validation on complaint insert
-- Try to create complaint with asset that doesn't belong to the room (should fail)
-- Get asset from one room
SELECT asset_id, room_id FROM asset LIMIT 1;
-- Get a different room
SELECT room_id FROM room WHERE room_id != (SELECT room_id FROM asset LIMIT 1) LIMIT 1;

-- INSERT INTO complaint (reporter_id, room_id, asset_id, category_id, description, priority)
-- VALUES (<student_id>, <different_room_id>, <asset_id>, <category_id>, 'Test: Invalid asset', 'low');
-- Expected: Error about asset not belonging to room

-- =============================================================================
-- SECTION 9: Transactions
-- =============================================================================

-- Query 26: Transaction - Successful commit
START TRANSACTION;

-- Create a new complaint
INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
SELECT
    (SELECT user_id FROM users WHERE identifier = '1RV21CS002'),
    (SELECT room_id FROM room WHERE type = 'classroom' LIMIT 1),
    (SELECT category_id FROM complaint_category WHERE name = 'furniture'),
    'Transaction Test: Broken bench',
    'low';

SET @new_complaint_id = LAST_INSERT_ID();

-- Assign it
INSERT INTO assignment (complaint_id, staff_id, assigned_by, remarks, is_active)
SELECT
    @new_complaint_id,
    (SELECT user_id FROM users u JOIN role r ON u.role_id = r.role_id WHERE r.role_name = 'maintenance_staff' LIMIT 1),
    (SELECT user_id FROM users u JOIN role r ON u.role_id = r.role_id WHERE r.role_name = 'admin' LIMIT 1),
    'Transaction test assignment',
    TRUE;

-- Update status
UPDATE complaint SET status = 'assigned' WHERE complaint_id = @new_complaint_id;

COMMIT;

-- Verify
SELECT * FROM complaint WHERE complaint_id = @new_complaint_id;
SELECT * FROM assignment WHERE complaint_id = @new_complaint_id;

-- Query 27: Transaction - Rollback on error
START TRANSACTION;

-- Create another complaint
INSERT INTO complaint (reporter_id, room_id, category_id, description, priority)
SELECT
    (SELECT user_id FROM users WHERE identifier = '1RV21CS003'),
    (SELECT room_id FROM room WHERE type = 'lab' LIMIT 1),
    (SELECT category_id FROM complaint_category WHERE name = 'network'),
    'Transaction Rollback Test',
    'medium';

SET @rollback_complaint_id = LAST_INSERT_ID();

-- Try an invalid operation (will fail)
-- UPDATE complaint SET status = 'closed' WHERE complaint_id = @rollback_complaint_id;
-- This should fail due to trigger validation

ROLLBACK;

-- Verify rollback - complaint should not exist
SELECT COUNT(*) AS should_be_zero FROM complaint WHERE description = 'Transaction Rollback Test';

-- =============================================================================
-- SECTION 10: Advanced Analytics Queries
-- =============================================================================

-- Query 28: Resolution time analysis
SELECT
    b.name AS building_name,
    cc.name AS category_name,
    COUNT(c.complaint_id) AS total_complaints,
    AVG(TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)) AS avg_resolution_hours,
    MIN(TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)) AS min_resolution_hours,
    MAX(TIMESTAMPDIFF(HOUR, c.created_at, c.closed_at)) AS max_resolution_hours
FROM complaint c
JOIN room r ON c.room_id = r.room_id
JOIN floor f ON r.floor_id = f.floor_id
JOIN building b ON f.building_id = b.building_id
JOIN complaint_category cc ON c.category_id = cc.category_id
WHERE c.closed_at IS NOT NULL
GROUP BY b.name, cc.name
HAVING COUNT(c.complaint_id) > 0
ORDER BY avg_resolution_hours DESC;

-- Query 29: Feedback rating analysis
SELECT
    c.priority,
    COUNT(f.feedback_id) AS feedback_count,
    AVG(f.rating) AS avg_rating,
    SUM(CASE WHEN f.rating >= 4 THEN 1 ELSE 0 END) AS positive_feedback,
    SUM(CASE WHEN f.rating <= 2 THEN 1 ELSE 0 END) AS negative_feedback
FROM complaint c
LEFT JOIN feedback f ON c.complaint_id = f.complaint_id
WHERE f.feedback_id IS NOT NULL
GROUP BY c.priority;

-- Query 30: Monthly complaint trends (last 3 months)
SELECT
    DATE_FORMAT(created_at, '%Y-%m') AS month,
    priority,
    COUNT(*) AS complaint_count
FROM complaint
WHERE created_at >= DATE_SUB(NOW(), INTERVAL 3 MONTH)
GROUP BY DATE_FORMAT(created_at, '%Y-%m'), priority
ORDER BY month DESC, priority;

-- =============================================================================
-- SECTION 11: Performance Analysis with EXPLAIN
-- =============================================================================

-- Query 31: EXPLAIN - Without index
EXPLAIN SELECT * FROM complaint WHERE status = 'assigned';

-- Query 32: EXPLAIN - With index (after running indexes.sql)
EXPLAIN SELECT * FROM complaint WHERE status = 'assigned' AND priority = 'high';

-- Query 33: EXPLAIN - JOIN query
EXPLAIN SELECT
    c.complaint_id,
    c.description,
    u.name AS reporter
FROM complaint c
JOIN users u ON c.reporter_id = u.user_id
WHERE c.status = 'assigned';

-- =============================================================================
-- Demo Complete
-- =============================================================================

SELECT 'All demo queries executed successfully!' AS status;
