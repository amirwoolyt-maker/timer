-- Rahyar Cloudflare D1 cross-device user data sync table

CREATE TABLE IF NOT EXISTS user_sync_items (
  user_id TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  PRIMARY KEY (user_id, entity_type, entity_id)
);

CREATE INDEX IF NOT EXISTS idx_user_sync_items_lookup
  ON user_sync_items (user_id, entity_type, updated_at);
