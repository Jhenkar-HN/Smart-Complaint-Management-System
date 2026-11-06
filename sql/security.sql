-- Smart Campus Resource & Complaint Management System
-- Database Security Configuration: Least-Privilege Role-Based Access Control

USE campus_complaint_db;

-- Drop existing accounts across localhost and wildcard hosts
DROP USER IF EXISTS 'app_user'@'%';
DROP USER IF EXISTS 'app_user'@'localhost';
DROP USER IF EXISTS 'migration_admin'@'%';
DROP USER IF EXISTS 'migration_admin'@'localhost';
DROP USER IF EXISTS 'readonly_user'@'%';
DROP USER IF EXISTS 'readonly_user'@'localhost';

-- 1. Create application user restricted to localhost only
CREATE USER 'app_user'@'localhost' IDENTIFIED BY 'app_password_change_me';

-- Grant SELECT across all schema tables and views
GRANT SELECT ON campus_complaint_db.* TO 'app_user'@'localhost';

-- Grant INSERT strictly on required transaction tables
GRANT INSERT ON campus_complaint_db.users TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.complaint TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.assignment TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.status_history TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.feedback TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.escalation_log TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.audit_log TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.device_token TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.room TO 'app_user'@'localhost';
GRANT INSERT ON campus_complaint_db.asset TO 'app_user'@'localhost';

-- Grant UPDATE strictly on mutable business entities
-- NOTE: status_history, audit_log, escalation_log, and room are immutable (NO UPDATE)
GRANT UPDATE ON campus_complaint_db.complaint TO 'app_user'@'localhost';
GRANT UPDATE ON campus_complaint_db.assignment TO 'app_user'@'localhost';
GRANT UPDATE ON campus_complaint_db.feedback TO 'app_user'@'localhost';
GRANT UPDATE ON campus_complaint_db.users TO 'app_user'@'localhost';
GRANT UPDATE ON campus_complaint_db.asset TO 'app_user'@'localhost';
GRANT UPDATE ON campus_complaint_db.device_token TO 'app_user'@'localhost';

-- Grant DELETE strictly on temporary/revocable tokens (NO DELETE on complaints, logs, history)
GRANT DELETE ON campus_complaint_db.device_token TO 'app_user'@'localhost';

-- Grant EXECUTE on stored procedures
GRANT EXECUTE ON PROCEDURE campus_complaint_db.assign_complaint TO 'app_user'@'localhost';
GRANT EXECUTE ON PROCEDURE campus_complaint_db.update_complaint_status TO 'app_user'@'localhost';
GRANT EXECUTE ON PROCEDURE campus_complaint_db.close_complaint TO 'app_user'@'localhost';
GRANT EXECUTE ON PROCEDURE campus_complaint_db.run_escalation_check TO 'app_user'@'localhost';

-- 2. Create migration/admin user for schema maintenance (localhost only)
CREATE USER 'migration_admin'@'localhost' IDENTIFIED BY 'admin_password_change_me';
GRANT ALL PRIVILEGES ON campus_complaint_db.* TO 'migration_admin'@'localhost';

-- 3. Create read-only user for audit and external reporting (localhost only)
CREATE USER 'readonly_user'@'localhost' IDENTIFIED BY 'readonly_password_change_me';
GRANT SELECT ON campus_complaint_db.* TO 'readonly_user'@'localhost';

-- Apply and refresh privileges
FLUSH PRIVILEGES;

-- Verify granted privileges
SHOW GRANTS FOR 'app_user'@'localhost';
SHOW GRANTS FOR 'migration_admin'@'localhost';
SHOW GRANTS FOR 'readonly_user'@'localhost';
