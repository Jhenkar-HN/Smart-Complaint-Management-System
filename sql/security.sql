-- Smart Campus Resource & Complaint Management System
-- Database Security Configuration

USE campus_complaint_db;

-- Drop users if they exist
DROP USER IF EXISTS 'app_user'@'%';
DROP USER IF EXISTS 'migration_admin'@'%';
DROP USER IF EXISTS 'readonly_user'@'%';

-- Create application user with least privileges
CREATE USER 'app_user'@'%' IDENTIFIED BY 'app_password_change_me';

-- Grant SELECT on all tables
GRANT SELECT ON campus_complaint_db.* TO 'app_user'@'%';

-- Grant INSERT on specific tables (users registration, complaints, assignments, audit)
GRANT INSERT ON campus_complaint_db.users TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.complaint TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.assignment TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.status_history TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.feedback TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.escalation_log TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.audit_log TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.device_token TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.room TO 'app_user'@'%';
GRANT INSERT ON campus_complaint_db.asset TO 'app_user'@'%';

-- Grant UPDATE on specific tables and columns
GRANT UPDATE ON campus_complaint_db.complaint TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.assignment TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.status_history TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.feedback TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.users TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.room TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.asset TO 'app_user'@'%';
GRANT UPDATE ON campus_complaint_db.device_token TO 'app_user'@'%';

-- Grant DELETE on specific tables
GRANT DELETE ON campus_complaint_db.device_token TO 'app_user'@'%';

-- Grant EXECUTE on stored procedures
GRANT EXECUTE ON PROCEDURE campus_complaint_db.assign_complaint TO 'app_user'@'%';
GRANT EXECUTE ON PROCEDURE campus_complaint_db.update_complaint_status TO 'app_user'@'%';
GRANT EXECUTE ON PROCEDURE campus_complaint_db.close_complaint TO 'app_user'@'%';
GRANT EXECUTE ON PROCEDURE campus_complaint_db.run_escalation_check TO 'app_user'@'%';

-- Create migration/admin user with full privileges
CREATE USER 'migration_admin'@'%' IDENTIFIED BY 'admin_password_change_me';
GRANT ALL PRIVILEGES ON campus_complaint_db.* TO 'migration_admin'@'%';
GRANT SUPER ON *.* TO 'migration_admin'@'%';

-- Create read-only user for reporting
CREATE USER 'readonly_user'@'%' IDENTIFIED BY 'readonly_password_change_me';
GRANT SELECT ON campus_complaint_db.* TO 'readonly_user'@'%';

-- Apply changes
FLUSH PRIVILEGES;

-- Show granted privileges
SHOW GRANTS FOR 'app_user'@'%';
SHOW GRANTS FOR 'migration_admin'@'%';
SHOW GRANTS FOR 'readonly_user'@'%';

-- Security best practices checklist:
-- 1. ✓ Least privilege principle - app_user has minimal required permissions
-- 2. ✓ Separate accounts for different purposes (app, migration, readonly)
-- 3. ✓ No SUPER privilege for app_user
-- 4. ✓ Stored procedures for complex operations
-- 5. ✓ Views for read-only access patterns
-- 6. ✓ Password must be changed in production (see .env.example)
-- 7. Use SSL/TLS for database connections in production
-- 8. Implement connection pooling with max connections limit
-- 9. Enable binary logging for point-in-time recovery
-- 10. Regular backups with automated testing
