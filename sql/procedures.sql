-- Smart Campus Resource & Complaint Management System
-- Stored Procedures
--
-- All procedures use SQL SECURITY DEFINER: they run with the rights of their definer (root),
-- so app_user can change complaint, assignment and feedback rows ONLY through these procedures
-- even though it has no UPDATE privilege on those tables (see security.sql).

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
SQL SECURITY DEFINER
BEGIN
    DECLARE v_staff_role VARCHAR(50);
    DECLARE v_staff_status ENUM('active', 'inactive');
    DECLARE v_complaint_status VARCHAR(20);
    DECLARE error_msg VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @actor_user_id = NULL, @status_remarks = NULL;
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

    -- Check complaint exists and status (row lock serialises concurrent assignments)
    SELECT status INTO v_complaint_status
    FROM complaint
    WHERE complaint_id = p_complaint_id
    FOR UPDATE;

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

    -- Update complaint status to assigned (the trigger logs who did it)
    SET @actor_user_id = p_admin_id, @status_remarks = COALESCE(p_remarks, 'Assigned to staff');

    IF v_complaint_status = 'assigned' THEN
        -- Reassignment without a status change: the trigger will not fire, so log it here
        INSERT INTO status_history (complaint_id, old_status, new_status, changed_by, remarks)
        VALUES (p_complaint_id, 'assigned', 'assigned', p_admin_id,
                COALESCE(p_remarks, 'Reassigned to different staff'));
    ELSE
        UPDATE complaint
        SET status = 'assigned'
        WHERE complaint_id = p_complaint_id;
    END IF;

    SET @actor_user_id = NULL, @status_remarks = NULL;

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
SQL SECURITY DEFINER
BEGIN
    DECLARE v_current_status VARCHAR(20);
    DECLARE error_msg VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @actor_user_id = NULL, @status_remarks = NULL;
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT status INTO v_current_status
    FROM complaint
    WHERE complaint_id = p_complaint_id
    FOR UPDATE;

    IF v_current_status IS NULL THEN
        SET error_msg = 'Complaint does not exist';
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    IF v_current_status = p_new_status THEN
        SET error_msg = CONCAT('Complaint is already ', p_new_status);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
    END IF;

    -- The trigger validates the transition and writes status_history using these variables
    SET @actor_user_id = p_user_id, @status_remarks = p_remarks;

    UPDATE complaint
    SET status = p_new_status
    WHERE complaint_id = p_complaint_id;

    SET @actor_user_id = NULL, @status_remarks = NULL;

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
SQL SECURITY DEFINER
BEGIN
    DECLARE v_new_status VARCHAR(20);
    DECLARE error_msg VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @actor_user_id = NULL, @status_remarks = NULL;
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

    -- Update complaint status (trigger validates and logs the transition)
    SET @actor_user_id = p_user_id,
        @status_remarks = COALESCE(p_comment, IF(p_accept, 'Feedback accepted', 'Feedback rejected'));

    UPDATE complaint
    SET status = v_new_status
    WHERE complaint_id = p_complaint_id;

    SET @actor_user_id = NULL, @status_remarks = NULL;

    -- Insert audit log
    INSERT INTO audit_log (user_id, action, entity, entity_id)
    VALUES (p_user_id, CONCAT('FEEDBACK_', IF(p_accept, 'ACCEPT', 'REJECT')), 'complaint', p_complaint_id);

    COMMIT;
END$$

-- Procedure 4: Run escalation check (called by event and on-demand)
DROP PROCEDURE IF EXISTS run_escalation_check$$
CREATE PROCEDURE run_escalation_check()
SQL SECURITY DEFINER
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_complaint_id INT;
    DECLARE v_priority VARCHAR(10);
    DECLARE v_max_hours INT;
    DECLARE v_hours_elapsed DECIMAL(10, 2);
    DECLARE v_escalation_level TINYINT;
    DECLARE v_building_authority INT;
    DECLARE v_default_authority INT;
    DECLARE v_target INT;

    -- Escalation target: the building's own authority if it has an active one
    DECLARE cur CURSOR FOR
        SELECT
            c.complaint_id,
            c.priority,
            c.escalation_level,
            ep.max_hours,
            TIMESTAMPDIFF(HOUR, c.created_at, NOW()) AS hours_elapsed,
            ba.user_id AS building_authority
        FROM complaint c
        JOIN escalation_policy ep ON c.priority = ep.priority
        JOIN room r ON c.room_id = r.room_id
        JOIN floor f ON r.floor_id = f.floor_id
        JOIN building b ON f.building_id = b.building_id
        LEFT JOIN users ba ON b.authority_id = ba.user_id AND ba.status = 'active'
        WHERE c.status NOT IN ('resolved', 'closed')
          AND TIMESTAMPDIFF(HOUR, c.created_at, NOW()) > (ep.max_hours * (c.escalation_level + 1))
          AND NOT EXISTS (
              SELECT 1 FROM escalation_log el
              WHERE el.complaint_id = c.complaint_id
                AND el.level = c.escalation_level + 1
          );

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    -- Fallback target when a building has no authority: any active authority, then any admin
    SELECT u.user_id INTO v_default_authority
    FROM users u
    JOIN role r ON u.role_id = r.role_id
    WHERE r.role_name = 'authority'
      AND u.status = 'active'
    ORDER BY u.user_id
    LIMIT 1;

    IF v_default_authority IS NULL THEN
        SELECT u.user_id INTO v_default_authority
        FROM users u
        JOIN role r ON u.role_id = r.role_id
        WHERE r.role_name = 'admin'
          AND u.status = 'active'
        ORDER BY u.user_id
        LIMIT 1;
    END IF;

    -- The SELECT INTOs above fire the NOT FOUND handler when they match no row, so reset the flag
    -- before the cursor loop (otherwise the loop would exit on its first iteration).
    SET done = FALSE;

    START TRANSACTION;

    OPEN cur;

    read_loop: LOOP
        FETCH cur INTO v_complaint_id, v_priority, v_escalation_level, v_max_hours, v_hours_elapsed, v_building_authority;
        IF done THEN
            LEAVE read_loop;
        END IF;

        SET v_target = COALESCE(v_building_authority, v_default_authority);

        -- escalation_log.escalated_to is NOT NULL: with no authority or admin at all, skip the row
        IF v_target IS NOT NULL THEN
            -- Increment escalation level
            UPDATE complaint
            SET escalation_level = escalation_level + 1
            WHERE complaint_id = v_complaint_id;

            -- Log escalation
            INSERT INTO escalation_log (complaint_id, level, escalated_to)
            VALUES (v_complaint_id, v_escalation_level + 1, v_target);

            -- Insert status history
            INSERT INTO status_history (complaint_id, old_status, new_status, changed_by, remarks)
            SELECT
                v_complaint_id,
                status,
                status,
                v_target,
                CONCAT('Escalated to level ', v_escalation_level + 1, ' - overdue by ',
                       ROUND(v_hours_elapsed - v_max_hours * (v_escalation_level + 1), 1), ' hours')
            FROM complaint
            WHERE complaint_id = v_complaint_id;

            -- Insert audit log
            INSERT INTO audit_log (user_id, action, entity, entity_id)
            VALUES (v_target, CONCAT('ESCALATE_LEVEL_', v_escalation_level + 1), 'complaint', v_complaint_id);
        END IF;
    END LOOP;

    CLOSE cur;

    COMMIT;
END$$

-- Procedure 5: Change complaint priority (authority/admin), audited
DROP PROCEDURE IF EXISTS update_complaint_priority$$
CREATE PROCEDURE update_complaint_priority(
    IN p_complaint_id INT,
    IN p_priority VARCHAR(10),
    IN p_user_id INT
)
SQL SECURITY DEFINER
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    UPDATE complaint
    SET priority = p_priority
    WHERE complaint_id = p_complaint_id;

    INSERT INTO audit_log (user_id, action, entity, entity_id)
    VALUES (p_user_id, CONCAT('UPDATE_PRIORITY_', UPPER(p_priority)), 'complaint', p_complaint_id);

    COMMIT;
END$$

DELIMITER ;
