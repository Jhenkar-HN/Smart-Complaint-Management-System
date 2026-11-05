-- Smart Campus Resource & Complaint Management System
-- Stored Procedures

USE campus_complaint_db;

DELIMITER $$

-- Procedure 1: Assign complaint to maintenance staff
DROP PROCEDURE IF EXISTS assign_complaint$$
CREATE PROCEDURE assign_complaint(
    IN p_complaint_id INT,
    IN p_staff_id INT,
    IN p_admin_id INT,
    IN p_remarks TEXT
)
BEGIN
    DECLARE v_staff_role VARCHAR(50);
    DECLARE v_staff_status ENUM('active', 'inactive');
    DECLARE v_complaint_status VARCHAR(20);
    DECLARE error_msg VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Validate staff is maintenance_staff and active
    SELECT r.role_name, u.status INTO v_staff_role, v_staff_status
    FROM users u
    JOIN role r ON u.role_id = r.role_id
    WHERE u.user_id = p_staff_id;

    IF v_staff_role IS NULL THEN
        SET error_msg = 'Staff user does not exist';
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    IF v_staff_role != 'maintenance_staff' THEN
        SET error_msg = CONCAT('User is not maintenance staff, role is: ', v_staff_role);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    IF v_staff_status != 'active' THEN
        SET error_msg = 'Staff user is not active';
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    -- Check complaint exists and status
    SELECT status INTO v_complaint_status
    FROM complaint
    WHERE complaint_id = p_complaint_id;

    IF v_complaint_status IS NULL THEN
        SET error_msg = 'Complaint does not exist';
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    -- Can assign from registered, reopened, or reassign from assigned / in_progress
    IF v_complaint_status NOT IN ('registered', 'assigned', 'in_progress', 'reopened') THEN
        SET error_msg = CONCAT('Cannot assign complaint with status: ', v_complaint_status);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    -- Deactivate previous assignments
    UPDATE assignment
    SET is_active = FALSE
    WHERE complaint_id = p_complaint_id AND is_active = TRUE;

    -- Insert new assignment
    INSERT INTO assignment (complaint_id, staff_id, assigned_by, remarks, is_active)
    VALUES (p_complaint_id, p_staff_id, p_admin_id, p_remarks, TRUE);

    -- Update complaint status to assigned
    UPDATE complaint
    SET status = 'assigned'
    WHERE complaint_id = p_complaint_id;

    -- Insert audit log
    INSERT INTO audit_log (user_id, action, entity, entity_id)
    VALUES (p_admin_id, 'ASSIGN_COMPLAINT', 'complaint', p_complaint_id);

    COMMIT;
END$$

-- Procedure 2: Update complaint status with validation
DROP PROCEDURE IF EXISTS update_complaint_status$$
CREATE PROCEDURE update_complaint_status(
    IN p_complaint_id INT,
    IN p_new_status VARCHAR(20),
    IN p_user_id INT,
    IN p_remarks TEXT
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Update complaint (trigger validates transition)
    UPDATE complaint
    SET status = p_new_status
    WHERE complaint_id = p_complaint_id;

    -- Update status_history with remarks
    UPDATE status_history
    SET remarks = p_remarks, changed_by = p_user_id
    WHERE complaint_id = p_complaint_id
    ORDER BY history_id DESC LIMIT 1;

    -- Insert audit log
    INSERT INTO audit_log (user_id, action, entity, entity_id)
    VALUES (p_user_id, CONCAT('UPDATE_STATUS_', p_new_status), 'complaint', p_complaint_id);

    COMMIT;
END$$

-- Procedure 3: Close complaint with feedback
DROP PROCEDURE IF EXISTS close_complaint$$
CREATE PROCEDURE close_complaint(
    IN p_complaint_id INT,
    IN p_user_id INT,
    IN p_rating TINYINT,
    IN p_comment TEXT,
    IN p_accept BOOLEAN
)
BEGIN
    DECLARE v_new_status VARCHAR(20);
    DECLARE error_msg VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Validate rating
    IF p_rating < 1 OR p_rating > 5 THEN
        SET error_msg = 'Rating must be between 1 and 5';
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    -- Insert or update feedback
    INSERT INTO feedback (complaint_id, rating, comment)
    VALUES (p_complaint_id, p_rating, p_comment)
    ON DUPLICATE KEY UPDATE
        rating = p_rating,
        comment = p_comment,
        given_at = CURRENT_TIMESTAMP;

    -- Set status based on acceptance
    IF p_accept THEN
        SET v_new_status = 'closed';
    ELSE
        SET v_new_status = 'reopened';
    END IF;

    -- Update complaint status
    UPDATE complaint
    SET status = v_new_status
    WHERE complaint_id = p_complaint_id;

    -- Insert audit log
    INSERT INTO audit_log (user_id, action, entity, entity_id)
    VALUES (p_user_id, CONCAT('FEEDBACK_', IF(p_accept, 'ACCEPT', 'REJECT')), 'complaint', p_complaint_id);

    COMMIT;
END$$

-- Procedure 4: Run escalation check (called by event and on-demand)
DROP PROCEDURE IF EXISTS run_escalation_check$$
CREATE PROCEDURE run_escalation_check()
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_complaint_id INT;
    DECLARE v_priority VARCHAR(10);
    DECLARE v_max_hours INT;
    DECLARE v_hours_elapsed DECIMAL(10, 2);
    DECLARE v_escalation_level TINYINT;
    DECLARE v_authority_id INT;

    DECLARE cur CURSOR FOR
        SELECT
            c.complaint_id,
            c.priority,
            c.escalation_level,
            ep.max_hours,
            TIMESTAMPDIFF(HOUR, c.created_at, NOW()) AS hours_elapsed
        FROM complaint c
        JOIN escalation_policy ep ON c.priority = ep.priority
        WHERE c.status NOT IN ('resolved', 'closed')
          AND TIMESTAMPDIFF(HOUR, c.created_at, NOW()) > (ep.max_hours * (c.escalation_level + 1))
          AND NOT EXISTS (
              SELECT 1 FROM escalation_log el
              WHERE el.complaint_id = c.complaint_id
                AND el.level = c.escalation_level + 1
          );

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;

    -- Get authority user (HOD/coordinator)
    SELECT user_id INTO v_authority_id
    FROM users u
    JOIN role r ON u.role_id = r.role_id
    WHERE r.role_name = 'authority'
      AND u.status = 'active'
    LIMIT 1;

    IF v_authority_id IS NULL THEN
        -- Fallback to admin if no authority found
        SELECT user_id INTO v_authority_id
        FROM users u
        JOIN role r ON u.role_id = r.role_id
        WHERE r.role_name = 'admin'
          AND u.status = 'active'
        LIMIT 1;
    END IF;

    OPEN cur;

    read_loop: LOOP
        FETCH cur INTO v_complaint_id, v_priority, v_escalation_level, v_max_hours, v_hours_elapsed;
        IF done THEN
            LEAVE read_loop;
        END IF;

        -- Increment escalation level
        UPDATE complaint
        SET escalation_level = escalation_level + 1
        WHERE complaint_id = v_complaint_id;

        -- Log escalation
        INSERT INTO escalation_log (complaint_id, level, escalated_to)
        VALUES (v_complaint_id, v_escalation_level + 1, v_authority_id);

        -- Insert status history
        INSERT INTO status_history (complaint_id, old_status, new_status, changed_by, remarks)
        SELECT
            v_complaint_id,
            status,
            status,
            v_authority_id,
            CONCAT('Escalated to level ', v_escalation_level + 1, ' - overdue by ',
                   ROUND(v_hours_elapsed - v_max_hours, 1), ' hours')
        FROM complaint
        WHERE complaint_id = v_complaint_id;

        -- Insert audit log
        INSERT INTO audit_log (user_id, action, entity, entity_id)
        VALUES (v_authority_id, CONCAT('ESCALATE_LEVEL_', v_escalation_level + 1), 'complaint', v_complaint_id);

    END LOOP;

    CLOSE cur;
END$$

DELIMITER ;
