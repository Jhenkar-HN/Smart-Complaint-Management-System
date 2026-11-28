-- Smart Campus Resource & Complaint Management System
-- Database Schema (3NF)

DROP DATABASE IF EXISTS campus_complaint_db;
CREATE DATABASE campus_complaint_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE campus_complaint_db;

-- Building table
CREATE TABLE building (
    building_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    total_floors TINYINT NOT NULL CHECK (total_floors > 0),
    has_lift BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- Floor table
CREATE TABLE floor (
    floor_id INT AUTO_INCREMENT PRIMARY KEY,
    building_id INT NOT NULL,
    floor_no TINYINT NOT NULL CHECK (floor_no >= 0),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (building_id) REFERENCES building(building_id) ON DELETE CASCADE,
    UNIQUE KEY unique_floor (building_id, floor_no)
) ENGINE=InnoDB;

-- Role table
CREATE TABLE role (
    role_id INT AUTO_INCREMENT PRIMARY KEY,
    role_name VARCHAR(50) NOT NULL UNIQUE
) ENGINE=InnoDB;

-- Insert fixed roles
INSERT INTO role (role_name) VALUES
    ('student'),
    ('faculty'),
    ('maintenance_staff'),
    ('authority'),
    ('admin');

-- Users table
CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    identifier VARCHAR(50) NOT NULL UNIQUE COMMENT 'USN or Employee ID',
    password_hash VARCHAR(255) NOT NULL,
    role_id INT NOT NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (role_id) REFERENCES role(role_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

-- Authority (HOD / coordinator) responsible for a building's escalations.
-- Added after users exists because building is created first. NULL = fall back to any active authority.
ALTER TABLE building
    ADD COLUMN authority_id INT NULL COMMENT 'Authority who receives escalations for this building',
    ADD CONSTRAINT fk_building_authority FOREIGN KEY (authority_id) REFERENCES users(user_id) ON DELETE SET NULL;

-- Room table (depends on users for incharge_id FK)
CREATE TABLE room (
    room_id INT AUTO_INCREMENT PRIMARY KEY,
    floor_id INT NOT NULL,
    room_no VARCHAR(20) NOT NULL,
    name VARCHAR(100) NOT NULL,
    type ENUM('classroom', 'lab', 'staffroom', 'office', 'washroom', 'lift', 'staircase') NOT NULL,
    capacity INT NULL CHECK (capacity IS NULL OR capacity > 0),
    incharge_id INT NULL COMMENT 'Faculty in-charge for labs',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (floor_id) REFERENCES floor(floor_id) ON DELETE CASCADE,
    FOREIGN KEY (incharge_id) REFERENCES users(user_id) ON DELETE SET NULL,
    UNIQUE KEY unique_room (floor_id, room_no)
) ENGINE=InnoDB;

-- Faculty specialization table
CREATE TABLE faculty (
    user_id INT PRIMARY KEY,
    designation VARCHAR(100) NOT NULL,
    staffroom_id INT NULL,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    FOREIGN KEY (staffroom_id) REFERENCES room(room_id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- Device token table (for push notifications)
CREATE TABLE device_token (
    token_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    token VARCHAR(500) NOT NULL,
    platform ENUM('android', 'ios', 'web') NOT NULL,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    UNIQUE KEY unique_user_token (user_id, token)
) ENGINE=InnoDB;

-- Asset table
CREATE TABLE asset (
    asset_id INT AUTO_INCREMENT PRIMARY KEY,
    room_id INT NOT NULL,
    name VARCHAR(100) NOT NULL,
    category ENUM('electrical', 'network', 'furniture', 'equipment', 'plumbing') NOT NULL,
    installation_date DATE NULL,
    working_status ENUM('working', 'faulty', 'under_repair', 'retired') NOT NULL DEFAULT 'working',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (room_id) REFERENCES room(room_id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Complaint category table
CREATE TABLE complaint_category (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
) ENGINE=InnoDB;

-- Insert fixed complaint categories
INSERT INTO complaint_category (name) VALUES
    ('electrical'),
    ('network'),
    ('furniture'),
    ('cleaning'),
    ('plumbing'),
    ('equipment');

-- Complaint table
CREATE TABLE complaint (
    complaint_id INT AUTO_INCREMENT PRIMARY KEY,
    reporter_id INT NOT NULL,
    room_id INT NOT NULL,
    asset_id INT NULL COMMENT 'NULL for general room complaints',
    category_id INT NOT NULL,
    description TEXT NOT NULL,
    priority ENUM('low', 'medium', 'high') NOT NULL DEFAULT 'medium',
    status ENUM('registered', 'assigned', 'in_progress', 'resolved', 'closed', 'reopened') NOT NULL DEFAULT 'registered',
    escalation_level TINYINT NOT NULL DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    closed_at TIMESTAMP NULL,
    FOREIGN KEY (reporter_id) REFERENCES users(user_id) ON DELETE RESTRICT,
    FOREIGN KEY (room_id) REFERENCES room(room_id) ON DELETE RESTRICT,
    FOREIGN KEY (asset_id) REFERENCES asset(asset_id) ON DELETE SET NULL,
    FOREIGN KEY (category_id) REFERENCES complaint_category(category_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

-- Assignment table (tracks complaint assignments and reassignments)
CREATE TABLE assignment (
    assignment_id INT AUTO_INCREMENT PRIMARY KEY,
    complaint_id INT NOT NULL,
    staff_id INT NOT NULL,
    assigned_by INT NOT NULL COMMENT 'Admin or authority user_id',
    assigned_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    remarks TEXT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    FOREIGN KEY (complaint_id) REFERENCES complaint(complaint_id) ON DELETE CASCADE,
    FOREIGN KEY (staff_id) REFERENCES users(user_id) ON DELETE RESTRICT,
    FOREIGN KEY (assigned_by) REFERENCES users(user_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

-- Status history table
CREATE TABLE status_history (
    history_id INT AUTO_INCREMENT PRIMARY KEY,
    complaint_id INT NOT NULL,
    old_status VARCHAR(20) NULL,
    new_status VARCHAR(20) NOT NULL,
    changed_by INT NOT NULL,
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    remarks TEXT NULL,
    FOREIGN KEY (complaint_id) REFERENCES complaint(complaint_id) ON DELETE CASCADE,
    FOREIGN KEY (changed_by) REFERENCES users(user_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

-- Feedback table
CREATE TABLE feedback (
    feedback_id INT AUTO_INCREMENT PRIMARY KEY,
    complaint_id INT NOT NULL UNIQUE,
    rating TINYINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment TEXT NULL,
    given_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (complaint_id) REFERENCES complaint(complaint_id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Escalation policy table
CREATE TABLE escalation_policy (
    priority ENUM('low', 'medium', 'high') PRIMARY KEY,
    max_hours INT NOT NULL CHECK (max_hours > 0)
) ENGINE=InnoDB;

-- Insert escalation policies
INSERT INTO escalation_policy (priority, max_hours) VALUES
    ('high', 48),
    ('medium', 96),
    ('low', 168);

-- Escalation log table
CREATE TABLE escalation_log (
    escalation_id INT AUTO_INCREMENT PRIMARY KEY,
    complaint_id INT NOT NULL,
    level TINYINT NOT NULL,
    escalated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    escalated_to INT NOT NULL COMMENT 'Authority user_id',
    FOREIGN KEY (complaint_id) REFERENCES complaint(complaint_id) ON DELETE CASCADE,
    FOREIGN KEY (escalated_to) REFERENCES users(user_id) ON DELETE RESTRICT
) ENGINE=InnoDB;

-- Audit log table
CREATE TABLE audit_log (
    audit_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NULL,
    action VARCHAR(100) NOT NULL,
    entity VARCHAR(50) NOT NULL,
    entity_id INT NULL,
    at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- Enable Event Scheduler (required for automatic escalation)
SET GLOBAL event_scheduler = ON;
