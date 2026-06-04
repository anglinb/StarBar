CREATE TABLE IF NOT EXISTS licenses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  license_key TEXT NOT NULL UNIQUE,
  purchaser_email TEXT NOT NULL,
  stripe_checkout_session_id TEXT UNIQUE,
  source TEXT NOT NULL DEFAULT 'stripe' CHECK (source IN ('stripe', 'grant')),
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'revoked', 'refunded')),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS licenses_purchaser_email_idx
  ON licenses (purchaser_email);

CREATE TABLE IF NOT EXISTS license_activations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  license_id INTEGER NOT NULL UNIQUE REFERENCES licenses(id) ON DELETE CASCADE,
  device_id TEXT NOT NULL,
  activated_at TEXT NOT NULL,
  last_checked_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS license_activations_device_id_idx
  ON license_activations (device_id);
