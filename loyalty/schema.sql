-- Las Cafe loyalty: D1 schema. Safe to run more than once.

CREATE TABLE IF NOT EXISTS branches (
  id   INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS staff (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL UNIQUE,          -- used as the login username
  pin_hash   TEXT NOT NULL,                 -- "salt:pbkdf2" (never the raw PIN)
  branch_id  INTEGER NOT NULL REFERENCES branches(id),
  active     INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL
);

-- One card per customer, shared by every branch.
CREATE TABLE IF NOT EXISTS customers (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  phone            TEXT NOT NULL UNIQUE,    -- normalized: 9665XXXXXXXX
  name             TEXT NOT NULL,
  card_code        TEXT NOT NULL UNIQUE,    -- what the QR / wallet pass holds, e.g. LAS-K7M2Q9XP
  cups             INTEGER NOT NULL DEFAULT 0,
  points           INTEGER NOT NULL DEFAULT 0,
  rewards_redeemed INTEGER NOT NULL DEFAULT 0,
  last_stamp_at    INTEGER,                 -- ms epoch, drives the 3-hour limit
  created_at       INTEGER NOT NULL
);

-- Audit log: every action, with staff name and branch (denormalized so history never changes).
-- type: register | stamp | visit (under min amount, no cup) | redeem | redeem_failed
CREATE TABLE IF NOT EXISTS transactions (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  customer_id  INTEGER NOT NULL REFERENCES customers(id),
  type         TEXT NOT NULL,
  amount       REAL,
  cups_after   INTEGER,
  points_delta INTEGER NOT NULL DEFAULT 0,
  staff_id     INTEGER,
  staff_name   TEXT NOT NULL,
  branch_id    INTEGER,
  branch_name  TEXT,
  note         TEXT,
  created_at   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_tx_created  ON transactions(created_at);
CREATE INDEX IF NOT EXISTS idx_tx_customer ON transactions(customer_id);
CREATE INDEX IF NOT EXISTS idx_tx_branch   ON transactions(branch_id, created_at);

-- Short-lived counters that slow down guessing of phone numbers and PINs.
CREATE TABLE IF NOT EXISTS rate_limits (
  key TEXT NOT NULL,
  ts  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_rate ON rate_limits(key, ts);

-- Points carried over from Bonat, per phone, so importing a newer file never counts them twice.
CREATE TABLE IF NOT EXISTS bonat_import (
  phone       TEXT PRIMARY KEY,
  points      INTEGER NOT NULL,
  imported_at INTEGER NOT NULL
);

-- Stamps the cashier undid. The original log row stays; reports skip it.
CREATE TABLE IF NOT EXISTS voided (
  tx_id INTEGER PRIMARY KEY
);

-- Products a customer can get with points (copied from the Bonat rewards list). Prices are edited in /admin.
CREATE TABLE IF NOT EXISTS rewards (
  id     INTEGER PRIMARY KEY AUTOINCREMENT,
  name   TEXT NOT NULL UNIQUE,
  points INTEGER NOT NULL,
  active INTEGER NOT NULL DEFAULT 1,
  in_stock INTEGER NOT NULL DEFAULT 1   -- 0 = shown to customers as "not available now"
);
-- (already-created table: ALTER TABLE rewards ADD COLUMN in_stock INTEGER NOT NULL DEFAULT 1;)
INSERT OR IGNORE INTO rewards (name, points) VALUES
  ('براوني بايتس', 72), ('ميني كوكيز', 72), ('إسبريسو', 88), ('ساندوتش كوكيز', 88),
  ('قهوة اليوم حار كبير', 100), ('أمريكانو', 100), ('قهوة اليوم بارد كبير', 100),
  ('فطيرة لاس', 115), ('سبانيش لاتيه', 124), ('كابتشينو', 128), ('لاتيه حار', 128),
  ('موهيتو ليو', 130), ('آيس تي خوخ', 130), ('موهيتو تيلا', 130), ('تروبيكال لاس', 130), ('موهيتو زينج', 130),
  ('V60 حار', 150), ('كوكيز فخار صغير', 152), ('V60 آيس', 160), ('موهيتو قهوة', 190),
  ('كوكيز فخار كبير', 200), ('كيكة العسل', 224), ('بودنج الشوكولاتة', 224), ('حلى الشوكولاتة', 224),
  ('سان سبستيان', 224), ('تيراميسو', 224), ('تشيز كيك البسبوسة', 232), ('فرنش توست', 280);

-- What a customer tapped "request from the cashier" on: one pending request per customer, valid 30 minutes.
CREATE TABLE IF NOT EXISTS reward_requests (
  customer_id INTEGER PRIMARY KEY,
  reward_id   INTEGER NOT NULL,
  created_at  INTEGER NOT NULL,
  token       TEXT
);
-- (already-created table: ALTER TABLE reward_requests ADD COLUMN token TEXT;)

-- All business rules live here, so changing a rule never needs a schema change.
CREATE TABLE IF NOT EXISTS settings (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- coffee beans and granola (ids 29-40)
INSERT OR IGNORE INTO rewards (name, points) VALUES
  ('جرانولا لاس', 189),
  ('أثيوبي - همبيلا - مجفف · 250غم', 476),
  ('أثيوبي - همبيلا - مجفف · 1كغم', 1414),
  ('سلڤادوري - لاماجادا - مغسول · 250غم', 441),
  ('سلڤادوري - لاماجادا - مغسول · 1كغم', 1246),
  ('كولومبي - مونتي - مجفف · 250غم', 490),
  ('كولومبي - مونتي - مجفف · 1كغم', 1456),
  ('يمني - مجفف لاهوائي · 125غم', 469),
  ('كولومبي - كاستيلينا - إنفيوجن · 125غم', 490),
  ('كولومبي - ميلو يلو - إنفيوجن · 125غم', 427),
  ('أوغندي - روينزوري - مجفف · 250غم', 364),
  ('أوغندي - روينزوري - مجفف · 1كغم', 1057);

INSERT OR IGNORE INTO branches (name) VALUES ('العليا'), ('الملقا'), ('جدة');

INSERT OR IGNORE INTO settings (key, value) VALUES
  ('min_amount',           '10'),   -- SAR needed for a cup + points
  ('cups_per_reward',      '5'),    -- cups to fill the card (next drink is free)
  ('points_per_riyal',     '1'),    -- points earned per riyal on a qualifying bill
  ('stamp_cooldown_hours', '0'),    -- hours between stamps; 0 = no limit
  -- Points redemption is not decided yet. When it is, edit this one value:
  ('points_redemption',    '{"enabled":false,"points_needed":null,"value_sar":null}'),
  ('wallet_apple_url',     ''),
  ('wallet_google_url',    '');
