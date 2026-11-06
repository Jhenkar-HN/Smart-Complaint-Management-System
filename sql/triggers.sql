-- Smart Campus Resource & Complaint Management System
-- Triggers for business logic enforcement

USE campus_complaint_db;

DELIMITER $$

-- Trigger 1: AFTER INSERT on complaint - create initial status_history entry
DROP TRIGGER IF EXISTS trg_complaint_after_insert$$
CREATE TRIGGER trg_complaint_after_insert
AFTER INSERT ON complaint
FOR EACH ROW
BEGIN
    INSERT INTO status_history (complaint_id, old_status, new_status, changed_by, remarks)
    VALUES (NEW.complaint_id, NULL, 'registered', NEW.reporter_id, 'Complaint created');
END$$

-- Trigger 2: BEFORE UPDATE on complaint - validate status transitions
DROP TRIGGER IF EXISTS trg_complaint_before_update$$
CREATE TRIGGER trg_complaint_before_update
BEFORE UPDATE ON complaint
FOR EACH ROW
BEGIN
    DECLARE error_msg VARCHAR(255);

    -- Set updated_at
    SET NEW.updated_at = CURRENT_TIMESTAMP;

    -- Set closed_at when status becomes closed
    IF NEW.status = 'closed' AND OLD.status != 'closed' THEN
        SET NEW.closed_at = CURRENT_TIMESTAMP;
    END IF;

    -- Validate status transitions only if status changed
    IF OLD.status != NEW.status THEN
        -- Valid transitions:
        -- registered -> assigned
        -- assigned -> in_progress, assigned (reassignment)
        -- in_progress -> resolved, assigned (reassignment mid-work)
        -- resolved -> closed, reopened
        -- reopened -> assigned

        CASE OLD.status
            WHEN 'registered' THEN
                IF NEW.status NOT IN ('assigned') THEN
                    SET error_msg = CONCAT('Invalid transition from registered to ', NEW.status);
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
                END IF;

            WHEN 'assigned' THEN
                IF NEW.status NOT IN ('in_progress', 'assigned') THEN
                    SET error_msg = CONCAT('Invalid transition from assigned to ', NEW.status);
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
                END IF;

            WHEN 'in_progress' THEN
                IF NEW.status NOT IN ('resolved', 'assigned') THEN
                    SET error_msg = CONCAT('Invalid transition from in_progress to ', NEW.status);
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
                END IF;

            WHEN 'resolved' THEN
                IF NEW.status NOT IN ('closed', 'reopened') THEN
                    SET error_msg = CONCAT('Invalid transition from resolved to ', NEW.status);
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
                END IF;

            WHEN 'reopened' THEN
                IF NEW.status NOT IN ('assigned') THEN
                    SET error_msg = CONCAT('Invalid transition from reopened to ', NEW.status);
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
                END IF;

            WHEN 'closed' THEN
                -- Closed complaints should not transition (except for data fixes)
                SET error_msg = CONCAT('Cannot transition from closed to ', NEW.status);
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = error_msg;
        END CASE;
    END IF;
END$$

-- Trigger 3: AFTER UPDATE on complaint - log status changes
DROP TRIGGER IF EXISTS trg_complaint_after_update$$
CREATE TRIGGER trg_complaint_after_update
AFTER UPDATE ON complaint
FOR EACH ROW
BEGIN
    -- Log status change if status changed.
    -- A trigger cannot see who the application user is, so the stored procedures publish the
    -- acting user and remarks in session variables first. status_history is then written once
    -- and never edited. A direct UPDATE (no procedure) falls back to the reporter.
    IF OLD.status != NEW.status THEN
        INSERT INTO status_history (complaint_id, old_status, new_status, changed_by, remarks)
        VALUES (NEW.complaint_id, OLD.status, NEW.status,
                COALESCE(@actor_user_id, NEW.reporter_id),
                COALESCE(@status_remarks, 'Status updated'));
    END IF;
END$$

-- Trigger 4: BEFORE INSERT on complaint - validate asset belongs to room
DROP TRIGGER IF EXISTS trg_complaint_validate_asset$$
CREATE TRIGGER trg_complaint_validate_asset
BEFORE INSERT ON complaint
FOR EACH ROW
BEGIN
    DECLARE asset_room_id INT;

    IF NEW.asset_id IS NOT NULL THEN
        -- Check if asset exists and belongs to the specified room
        SELECT room_id INTO asset_room_id
        FROM asset
        WHERE asset_id = NEW.asset_id;

        IF asset_room_id IS NULL THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Asset does not exist';
        END IF;

        IF asset_room_id != NEW.room_id THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Asset does not belong to the specified room';
        END IF;
    END IF;
END$$

-- Trigger 5: AFTER INSERT on complaint - mark asset as faulty
DROP TRIGGER IF EXISTS trg_complaint_mark_asset_faulty$$
CREATE TRIGGER trg_complaint_mark_asset_faulty
AFTER INSERT ON complaint
FOR EACH ROW
BEGIN
    IF NEW.asset_id IS NOT NULL THEN
        UPDATE asset
        SET working_status = 'faulty'
        WHERE asset_id = NEW.asset_id;
    END IF;
END$$

-- Trigger 6: AFTER UPDATE on complaint - restore asset status when closed
DROP TRIGGER IF EXISTS trg_complaint_restore_asset$$
CREATE TRIGGER trg_complaint_restore_asset
AFTER UPDATE ON complaint
FOR EACH ROW
BEGIN
    DECLARE other_open_complaints INT;

    -- When complaint is closed, check if asset can be marked as working
    IF NEW.status = 'closed' AND OLD.status != 'closed' AND NEW.asset_id IS NOT NULL THEN
        -- Count other open complaints for this asset
        SELECT COUNT(*) INTO other_open_complaints
        FROM complaint
        WHERE asset_id = NEW.asset_id
          AND complaint_id != NEW.complaint_id
          AND status NOT IN ('closed', 'resolved');

        -- If no other open complaints, mark asset as working
        IF other_open_complaints = 0 THEN
            UPDATE asset
            SET working_status = 'working'
            WHERE asset_id = NEW.asset_id;
        END IF;
    END IF;
END$$

DELIMITER ;
