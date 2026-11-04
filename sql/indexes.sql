-- Smart Campus Resource & Complaint Management System
-- Performance Indexes

USE campus_complaint_db;

-- Indexes on complaint table (most frequently queried)
CREATE INDEX idx_complaint_status ON complaint(status);
CREATE INDEX idx_complaint_priority ON complaint(priority);
CREATE INDEX idx_complaint_room_id ON complaint(room_id);
CREATE INDEX idx_complaint_asset_id ON complaint(asset_id);
CREATE INDEX idx_complaint_reporter_id ON complaint(reporter_id);
CREATE INDEX idx_complaint_created_at ON complaint(created_at);
CREATE INDEX idx_complaint_escalation_level ON complaint(escalation_level);

-- Composite index for escalation queries
CREATE INDEX idx_complaint_status_priority_created ON complaint(status, priority, created_at);

-- Indexes on assignment table
CREATE INDEX idx_assignment_staff_id ON assignment(staff_id);
CREATE INDEX idx_assignment_complaint_id ON assignment(complaint_id);
CREATE INDEX idx_assignment_is_active ON assignment(is_active);

-- Indexes on status_history table
CREATE INDEX idx_status_history_complaint_id ON status_history(complaint_id);
CREATE INDEX idx_status_history_changed_at ON status_history(changed_at);

-- Indexes on room table
CREATE INDEX idx_room_floor_id ON room(floor_id);
CREATE INDEX idx_room_type ON room(type);
CREATE INDEX idx_room_incharge_id ON room(incharge_id);

-- Indexes on asset table
CREATE INDEX idx_asset_room_id ON asset(room_id);
CREATE INDEX idx_asset_category ON asset(category);
CREATE INDEX idx_asset_working_status ON asset(working_status);

-- Indexes on users table
CREATE INDEX idx_users_role_id ON users(role_id);
CREATE INDEX idx_users_status ON users(status);

-- Indexes on escalation_log table
CREATE INDEX idx_escalation_log_complaint_id ON escalation_log(complaint_id);
CREATE INDEX idx_escalation_log_escalated_to ON escalation_log(escalated_to);

-- Indexes on audit_log table
CREATE INDEX idx_audit_log_user_id ON audit_log(user_id);
CREATE INDEX idx_audit_log_entity ON audit_log(entity, entity_id);
CREATE INDEX idx_audit_log_at ON audit_log(at);

-- Indexes on device_token table
CREATE INDEX idx_device_token_user_id ON device_token(user_id);

-- Show index usage analysis
SELECT
    TABLE_NAME,
    INDEX_NAME,
    SEQ_IN_INDEX,
    COLUMN_NAME,
    CARDINALITY
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = 'campus_complaint_db'
  AND TABLE_NAME IN ('complaint', 'assignment', 'status_history', 'room', 'asset')
ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX;
