ALTER TABLE licenses
ADD COLUMN stripe_mode TEXT CHECK (stripe_mode IN ('test', 'live'));

UPDATE licenses
SET stripe_mode = 'test'
WHERE source = 'stripe'
  AND stripe_mode IS NULL;

CREATE INDEX IF NOT EXISTS licenses_stripe_mode_idx
  ON licenses (stripe_mode);
