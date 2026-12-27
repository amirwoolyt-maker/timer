-- Add email + password auth & password reset columns to users

ALTER TABLE users ADD COLUMN password_hash TEXT;
ALTER TABLE users ADD COLUMN password_salt TEXT;
ALTER TABLE users ADD COLUMN email_verified INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN reset_code_hash TEXT;
ALTER TABLE users ADD COLUMN reset_expires_at INTEGER;
ALTER TABLE users ADD COLUMN reset_attempts INTEGER NOT NULL DEFAULT 0;
