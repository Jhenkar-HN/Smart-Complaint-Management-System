-- Smart Campus Resource & Complaint Management System
-- MySQL Event for automatic escalation

USE campus_complaint_db;

DELIMITER $$

-- Event: Run escalation check every 30 minutes
DROP EVENT IF EXISTS evt_escalation_check$$
CREATE EVENT evt_escalation_check
ON SCHEDULE EVERY 30 MINUTE
STARTS CURRENT_TIMESTAMP
DO
BEGIN
    CALL run_escalation_check();
END$$

DELIMITER ;

-- Verify event scheduler is enabled
SHOW VARIABLES LIKE 'event_scheduler';

-- Enable if not already enabled
SET GLOBAL event_scheduler = ON;
