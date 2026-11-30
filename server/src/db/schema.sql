-- Confluo database schema (version 1). See spec §7 for the reasoning behind each table.
-- All timestamps are ISO 8601 UTC strings 'YYYY-MM-DDTHH:MM:SS.sssZ' so they sort correctly as text.

-- Pairing and sessions ---------------------------------------------------
CREATE TABLE IF NOT EXISTS pairing_codes (
  id           INTEGER PRIMARY KEY,
  code_hash    TEXT NOT NULL UNIQUE,              -- SHA-256 of the code; plaintext never stored
  expires_at   TEXT NOT NULL,                     -- created + 10 min
  used_at      TEXT,
  created_at   TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
  id           INTEGER PRIMARY KEY,
  token_hash   TEXT NOT NULL UNIQUE,              -- SHA-256 of the 256-bit bearer token
  device_name  TEXT NOT NULL,
  created_at   TEXT NOT NULL,
  last_used_at TEXT NOT NULL,
  expires_at   TEXT NOT NULL,                     -- created + 30 days (absolute)
  revoked_at   TEXT
);

-- OAuth in-flight state ---------------------------------------------------
CREATE TABLE IF NOT EXISTS oauth_states (
  state          TEXT PRIMARY KEY,                -- 256-bit random, URL-safe
  platform       TEXT NOT NULL CHECK (platform IN ('instagram','mastodon')),
  session_id     INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  code_verifier  TEXT,                            -- PKCE (Mastodon only)
  expires_at     TEXT NOT NULL,                   -- created + 10 min
  used_at        TEXT,
  created_at     TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS pending_connections (  -- result of a callback, waiting for the app to claim it
  id               INTEGER PRIMARY KEY,
  handoff_hash     TEXT NOT NULL UNIQUE,          -- SHA-256 of the one-time handoff code
  session_id       INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  platform         TEXT NOT NULL CHECK (platform IN ('instagram','mastodon')),
  platform_user_id TEXT NOT NULL,
  handle           TEXT NOT NULL,
  display_name     TEXT,
  avatar_url       TEXT,
  access_token     TEXT NOT NULL,
  token_expires_at TEXT,
  token_issued_at  TEXT NOT NULL,
  expires_at       TEXT NOT NULL,                 -- created + 2 min
  used_at          TEXT,
  created_at       TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS mastodon_apps (
  instance      TEXT NOT NULL,
  redirect_uri  TEXT NOT NULL,
  client_id     TEXT NOT NULL,
  client_secret TEXT NOT NULL,
  scopes        TEXT NOT NULL,
  created_at    TEXT NOT NULL,
  PRIMARY KEY (instance, redirect_uri)            -- re-register automatically if the URL changes
);

-- Connected accounts and content ------------------------------------------
CREATE TABLE IF NOT EXISTS accounts (
  id               INTEGER PRIMARY KEY,
  platform         TEXT NOT NULL UNIQUE CHECK (platform IN ('instagram','mastodon')),
  platform_user_id TEXT NOT NULL,
  handle           TEXT NOT NULL,
  display_name     TEXT,
  avatar_url       TEXT,
  instance         TEXT,                          -- Mastodon only
  access_token     TEXT NOT NULL,
  token_issued_at  TEXT NOT NULL,
  token_expires_at TEXT,                          -- NULL for Mastodon (no expiry)
  status           TEXT NOT NULL DEFAULT 'ok' CHECK (status IN ('ok','reauth_required')),
  last_synced_at   TEXT,                          -- last fully successful sync for this platform
  connected_at     TEXT NOT NULL,
  updated_at       TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS posts (
  id                INTEGER PRIMARY KEY,
  account_id        INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  platform          TEXT NOT NULL CHECK (platform IN ('instagram','mastodon')),
  platform_post_id  TEXT NOT NULL,
  author_id         TEXT NOT NULL,
  author_handle     TEXT NOT NULL,
  author_name       TEXT,
  author_avatar_url TEXT,
  content_text      TEXT,                         -- plain text (Mastodon HTML parsed)
  content_warning   TEXT,                         -- Mastodon spoiler_text, else NULL
  is_sensitive      INTEGER NOT NULL DEFAULT 0 CHECK (is_sensitive IN (0,1)),
  boosted_by        TEXT,                         -- Mastodon booster handle
  permalink         TEXT,
  created_at        TEXT NOT NULL,                -- feed ordering key
  edited_at         TEXT,
  first_fetched_at  TEXT NOT NULL,
  last_fetched_at   TEXT NOT NULL,
  UNIQUE (account_id, platform_post_id)           -- the no-duplicates guarantee
);
CREATE INDEX IF NOT EXISTS posts_feed_order ON posts (created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS posts_author     ON posts (platform, author_id);

CREATE TABLE IF NOT EXISTS media (
  id          INTEGER PRIMARY KEY,
  post_id     INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  position    INTEGER NOT NULL,                   -- carousel order
  type        TEXT NOT NULL CHECK (type IN ('image','video','gif')),
  url         TEXT,                               -- NULL = unavailable (IG licensed audio, Mastodon processing)
  preview_url TEXT,
  alt_text    TEXT,
  UNIQUE (post_id, position)
);

-- Diagnostics --------------------------------------------------------------
CREATE TABLE IF NOT EXISTS sync_runs (
  id             INTEGER PRIMARY KEY,
  platform       TEXT NOT NULL,
  started_at     TEXT NOT NULL,
  finished_at    TEXT,
  outcome        TEXT NOT NULL CHECK (outcome IN ('success','partial','error','skipped')),
  endpoint       TEXT,                            -- method + host + path of the last request; no query string
  attempts       INTEGER,                         -- requests made incl. retries
  http_status    INTEGER,                         -- NULL = no HTTP response (timeout / network error)
  latency_ms     INTEGER,                         -- whole platform fetch incl. retries; NULL if not measured
  response_bytes INTEGER,                         -- NULL if no body received
  fetched_count  INTEGER,
  inserted_count INTEGER,
  updated_count  INTEGER,
  skipped_count  INTEGER,                         -- posts dropped by normaliser validation
  error_code     TEXT,
  error_message  TEXT                             -- sanitised, human-readable
);
CREATE INDEX IF NOT EXISTS sync_runs_recent ON sync_runs (platform, started_at DESC);
