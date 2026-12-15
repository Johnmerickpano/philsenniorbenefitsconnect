-- NET2 guide, sections 7.1 to 7.4
-- Run inside the MySQL console:   sudo mysql < schema.sql
-- IMPORTANT: change the password below before you run this file.

CREATE DATABASE IF NOT EXISTS mobile_app_db;

CREATE USER IF NOT EXISTS 'mobileuser'@'localhost'
IDENTIFIED BY 'ChangeThis_StrongPassword123!';

GRANT ALL PRIVILEGES ON mobile_app_db.* TO 'mobileuser'@'localhost';
FLUSH PRIVILEGES;

USE mobile_app_db;

CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    fullname VARCHAR(150) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
