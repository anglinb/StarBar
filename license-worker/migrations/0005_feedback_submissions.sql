CREATE TABLE IF NOT EXISTS feedback_submissions (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT NOT NULL,
  message TEXT NOT NULL,
  license_key TEXT,
  device_id TEXT,
  device_name TEXT,
  device_model TEXT,
  os_version TEXT,
  app_version TEXT,
  app_is_demo_mode INTEGER NOT NULL DEFAULT 0,
  subscription_status TEXT,
  subscription_plan_name TEXT,
  subscription_pricing TEXT,
  subscription_next_renewal_at TEXT,
  subscription_is_lifetime INTEGER,
  subscription_manage_available INTEGER,
  created_at TEXT NOT NULL,
  emailed_at TEXT,
  email_last_error TEXT
);

CREATE INDEX IF NOT EXISTS feedback_submissions_created_at_idx
  ON feedback_submissions (created_at);

CREATE INDEX IF NOT EXISTS feedback_submissions_email_idx
  ON feedback_submissions (email);

CREATE INDEX IF NOT EXISTS feedback_submissions_license_key_idx
  ON feedback_submissions (license_key);
