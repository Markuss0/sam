CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT,
  google_sub TEXT,
  status TEXT NOT NULL DEFAULT 'active',
  display_name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE users ALTER COLUMN password_hash DROP NOT NULL;
ALTER TABLE users ADD COLUMN IF NOT EXISTS google_sub TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'active';

DO $$
BEGIN
  ALTER TABLE users
    ADD CONSTRAINT users_status_check
    CHECK (status IN ('active', 'disabled'));
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_unique
  ON users(google_sub)
  WHERE google_sub IS NOT NULL;

CREATE TABLE IF NOT EXISTS user_profiles (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL,
  avatar_url TEXT,
  locale TEXT NOT NULL DEFAULT 'de-AT',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO user_profiles (user_id, display_name)
SELECT id, display_name
FROM users
ON CONFLICT (user_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS merchants (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  logo_url TEXT,
  stamp_nfc_enabled BOOLEAN NOT NULL DEFAULT true,
  stamp_receipts_enabled BOOLEAN NOT NULL DEFAULT true,
  opening_hours JSONB NOT NULL DEFAULT '[]'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE merchants ADD COLUMN IF NOT EXISTS logo_url TEXT;
ALTER TABLE merchants ADD COLUMN IF NOT EXISTS stamp_nfc_enabled BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE merchants ADD COLUMN IF NOT EXISTS stamp_receipts_enabled BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE merchants ADD COLUMN IF NOT EXISTS opening_hours JSONB NOT NULL DEFAULT '[]'::jsonb;

CREATE TABLE IF NOT EXISTS merchant_locations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id UUID NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  address TEXT NOT NULL,
  city TEXT NOT NULL,
  latitude NUMERIC(10, 7) NOT NULL,
  longitude NUMERIC(10, 7) NOT NULL,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id UUID NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  slug TEXT NOT NULL,
  name TEXT NOT NULL,
  stamp_goal INTEGER NOT NULL DEFAULT 10 CHECK (stamp_goal > 0),
  stamp_nfc_enabled BOOLEAN NOT NULL DEFAULT true,
  stamp_receipts_enabled BOOLEAN NOT NULL DEFAULT true,
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (merchant_id, slug)
);

ALTER TABLE products ADD COLUMN IF NOT EXISTS stamp_nfc_enabled BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE products ADD COLUMN IF NOT EXISTS stamp_receipts_enabled BOOLEAN NOT NULL DEFAULT true;

CREATE TABLE IF NOT EXISTS product_rewards (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT,
  required_stamps INTEGER NOT NULL CHECK (required_stamps > 0),
  active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (product_id, required_stamps)
);

CREATE TABLE IF NOT EXISTS stamp_cards (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  merchant_id UUID NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  stamp_count INTEGER NOT NULL DEFAULT 0 CHECK (stamp_count >= 0),
  stamp_goal INTEGER NOT NULL CHECK (stamp_goal > 0),
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'complete', 'redeemed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE stamp_cards
  DROP CONSTRAINT IF EXISTS stamp_cards_user_id_product_id_status_key;

CREATE TABLE IF NOT EXISTS stamps (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  stamp_card_id UUID NOT NULL REFERENCES stamp_cards(id) ON DELETE CASCADE,
  source_type TEXT NOT NULL CHECK (source_type IN ('nfc', 'receipt', 'manual')),
  source_id UUID,
  amount INTEGER NOT NULL DEFAULT 1 CHECK (amount > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS nfc_tags (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tag_uid TEXT NOT NULL UNIQUE,
  merchant_id UUID NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  station_id UUID REFERENCES merchant_locations(id) ON DELETE SET NULL,
  product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  reward_id UUID REFERENCES product_rewards(id) ON DELETE SET NULL,
  status TEXT NOT NULL DEFAULT 'active',
  token_mode TEXT NOT NULL DEFAULT 'signed',
  signature_secret TEXT,
  signature_required BOOLEAN NOT NULL DEFAULT true,
  rotating_code_hash TEXT,
  rotating_code_expires_at TIMESTAMPTZ,
  active BOOLEAN NOT NULL DEFAULT true,
  expires_at TIMESTAMPTZ,
  reassigned_to_tag_id UUID REFERENCES nfc_tags(id) ON DELETE SET NULL,
  reassigned_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS station_id UUID REFERENCES merchant_locations(id) ON DELETE SET NULL;
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS reward_id UUID REFERENCES product_rewards(id) ON DELETE SET NULL;
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'active';
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS token_mode TEXT NOT NULL DEFAULT 'signed';
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS rotating_code_hash TEXT;
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS rotating_code_expires_at TIMESTAMPTZ;
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS reassigned_to_tag_id UUID REFERENCES nfc_tags(id) ON DELETE SET NULL;
ALTER TABLE nfc_tags ADD COLUMN IF NOT EXISTS reassigned_at TIMESTAMPTZ;

DO $$
BEGIN
  ALTER TABLE nfc_tags
    ADD CONSTRAINT nfc_tags_status_check
    CHECK (status IN ('active', 'disabled', 'expired', 'reassigned'));
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER TABLE nfc_tags
    ADD CONSTRAINT nfc_tags_token_mode_check
    CHECK (token_mode IN ('signed', 'rotating'));
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

UPDATE nfc_tags
SET status = CASE
  WHEN active = false THEN 'disabled'
  WHEN expires_at IS NOT NULL AND expires_at < now() THEN 'expired'
  ELSE status
END;

CREATE TABLE IF NOT EXISTS nfc_scan_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  nfc_tag_id UUID REFERENCES nfc_tags(id) ON DELETE SET NULL,
  tag_uid TEXT,
  payload TEXT NOT NULL,
  nonce TEXT,
  status TEXT NOT NULL CHECK (status IN ('accepted', 'rejected')),
  reason TEXT,
  ip_address TEXT,
  user_agent TEXT,
  suspicious BOOLEAN NOT NULL DEFAULT false,
  risk_score INTEGER NOT NULL DEFAULT 0,
  risk_reasons TEXT[] NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE nfc_scan_logs ADD COLUMN IF NOT EXISTS tag_uid TEXT;
ALTER TABLE nfc_scan_logs ADD COLUMN IF NOT EXISTS ip_address TEXT;
ALTER TABLE nfc_scan_logs ADD COLUMN IF NOT EXISTS user_agent TEXT;
ALTER TABLE nfc_scan_logs ADD COLUMN IF NOT EXISTS suspicious BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE nfc_scan_logs ADD COLUMN IF NOT EXISTS risk_score INTEGER NOT NULL DEFAULT 0;
ALTER TABLE nfc_scan_logs ADD COLUMN IF NOT EXISTS risk_reasons TEXT[] NOT NULL DEFAULT '{}';

DO $$
BEGIN
  ALTER TABLE nfc_scan_logs
    ADD CONSTRAINT nfc_scan_logs_risk_score_check
    CHECK (risk_score >= 0 AND risk_score <= 100);
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS nfc_scan_logs_user_tag_nonce_unique
  ON nfc_scan_logs(user_id, nfc_tag_id, nonce)
  WHERE nonce IS NOT NULL AND status = 'accepted';

CREATE TABLE IF NOT EXISTS receipts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  merchant_id UUID REFERENCES merchants(id) ON DELETE SET NULL,
  receipt_hash TEXT NOT NULL,
  ocr_hash TEXT NOT NULL,
  field_hash TEXT,
  qr_hash TEXT,
  qr_format TEXT,
  qr_payload TEXT,
  qr_fields JSONB NOT NULL DEFAULT '{}'::jsonb,
  qr_validation JSONB NOT NULL DEFAULT '{}'::jsonb,
  receipt_date_validation JSONB NOT NULL DEFAULT '{}'::jsonb,
  bill_number TEXT,
  raw_text TEXT NOT NULL,
  total NUMERIC(10, 2),
  scanned_at TIMESTAMPTZ,
  merchant_selected_manually BOOLEAN NOT NULL DEFAULT false,
  duplicate_of UUID REFERENCES receipts(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (now() + interval '24 hours')
);

ALTER TABLE receipts ADD COLUMN IF NOT EXISTS ocr_hash TEXT;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS field_hash TEXT;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS qr_hash TEXT;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS qr_format TEXT;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS qr_payload TEXT;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS qr_fields JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS qr_validation JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS receipt_date_validation JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS merchant_selected_manually BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE receipts ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;

UPDATE receipts
SET expires_at = created_at + interval '24 hours'
WHERE expires_at IS NULL;

ALTER TABLE receipts ALTER COLUMN expires_at SET DEFAULT (now() + interval '24 hours');
ALTER TABLE receipts ALTER COLUMN expires_at SET NOT NULL;

DELETE FROM receipts
WHERE expires_at <= now();

UPDATE receipts
SET ocr_hash = encode(
  digest(regexp_replace(lower(trim(raw_text)), '[[:space:]]+', ' ', 'g'), 'sha256'),
  'hex'
)
WHERE ocr_hash IS NULL;

ALTER TABLE receipts ALTER COLUMN ocr_hash SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS receipts_user_hash_unique
  ON receipts(user_id, receipt_hash);

CREATE TABLE IF NOT EXISTS receipt_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  receipt_id UUID NOT NULL REFERENCES receipts(id) ON DELETE CASCADE,
  matched_product_id UUID REFERENCES products(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
  unit_price NUMERIC(10, 2),
  total_price NUMERIC(10, 2),
  user_edited BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE receipt_items ADD COLUMN IF NOT EXISTS user_edited BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS stamp_cards_user_id_idx ON stamp_cards(user_id);
CREATE UNIQUE INDEX IF NOT EXISTS stamp_cards_one_active_card_idx
  ON stamp_cards(user_id, product_id)
  WHERE status = 'active';
CREATE INDEX IF NOT EXISTS products_merchant_id_idx ON products(merchant_id);
CREATE INDEX IF NOT EXISTS product_rewards_product_id_idx ON product_rewards(product_id);
CREATE INDEX IF NOT EXISTS receipts_user_id_idx ON receipts(user_id);
CREATE INDEX IF NOT EXISTS receipts_user_ocr_hash_idx ON receipts(user_id, ocr_hash);
CREATE INDEX IF NOT EXISTS receipts_user_field_hash_idx ON receipts(user_id, field_hash)
  WHERE field_hash IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS receipts_user_qr_hash_unique
  ON receipts(user_id, qr_hash)
  WHERE qr_hash IS NOT NULL;
CREATE INDEX IF NOT EXISTS receipts_user_merchant_scanned_idx ON receipts(user_id, merchant_id, scanned_at);
CREATE INDEX IF NOT EXISTS receipts_user_bill_number_idx ON receipts(user_id, bill_number);
CREATE INDEX IF NOT EXISTS receipts_expires_at_idx ON receipts(expires_at);
CREATE INDEX IF NOT EXISTS nfc_scan_logs_user_id_idx ON nfc_scan_logs(user_id);
CREATE INDEX IF NOT EXISTS nfc_scan_logs_user_created_idx ON nfc_scan_logs(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS nfc_scan_logs_ip_created_idx ON nfc_scan_logs(ip_address, created_at DESC);
CREATE INDEX IF NOT EXISTS nfc_scan_logs_tag_created_idx ON nfc_scan_logs(nfc_tag_id, created_at DESC);
CREATE INDEX IF NOT EXISTS nfc_scan_logs_suspicious_idx
  ON nfc_scan_logs(created_at DESC)
  WHERE suspicious = true;
CREATE INDEX IF NOT EXISTS nfc_tags_merchant_id_idx ON nfc_tags(merchant_id);
CREATE INDEX IF NOT EXISTS nfc_tags_station_id_idx ON nfc_tags(station_id);
CREATE INDEX IF NOT EXISTS nfc_tags_product_id_idx ON nfc_tags(product_id);
CREATE INDEX IF NOT EXISTS nfc_tags_status_idx ON nfc_tags(status);
