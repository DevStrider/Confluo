-- Confluo database (SQLite). Applied on every start; every statement is
-- idempotent ("IF NOT EXISTS"), so an existing database keeps its data.

-- One row per app install (anonymous user created by POST /api/session).
CREATE TABLE IF NOT EXISTS users (
  id         INTEGER PRIMARY KEY,
  created_at TEXT    NOT NULL
);

-- Opaque tokens the Flutter app sends as "Authorization: Bearer <token>".
CREATE TABLE IF NOT EXISTS sessions (
  token      TEXT    PRIMARY KEY,
  user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TEXT    NOT NULL
);

-- A user's linked Twitch / Tumblr account, with the OAuth tokens.
-- At most one account per platform per user.
CREATE TABLE IF NOT EXISTS accounts (
  id               INTEGER PRIMARY KEY,
  user_id          INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  platform         TEXT    NOT NULL CHECK (platform IN ('twitch', 'tumblr')),
  platform_user_id TEXT    NOT NULL,
  username         TEXT    NOT NULL,
  access_token     TEXT    NOT NULL,
  refresh_token    TEXT,
  expires_at       INTEGER,            -- epoch milliseconds, NULL = unknown
  UNIQUE (user_id, platform)
);

-- Every post ever fetched, stored once. UNIQUE(platform, platform_post_id)
-- is what makes refreshing never create duplicates (upsert in postsRepo).
CREATE TABLE IF NOT EXISTS posts (
  id                INTEGER PRIMARY KEY,
  platform          TEXT NOT NULL CHECK (platform IN ('twitch', 'tumblr')),
  platform_post_id  TEXT NOT NULL,
  kind              TEXT NOT NULL,     -- text | photo | video | vod | clip
  author_id         TEXT NOT NULL,
  author_name       TEXT NOT NULL,
  author_avatar_url TEXT,
  title             TEXT,
  text              TEXT,
  post_url          TEXT NOT NULL,
  created_at        TEXT NOT NULL,     -- ISO-8601 UTC, when the post was published
  first_fetched_at  TEXT NOT NULL,
  last_fetched_at   TEXT NOT NULL,
  UNIQUE (platform, platform_post_id)
);

-- Photos, videos and embeds of a post, in display order.
CREATE TABLE IF NOT EXISTS media (
  id            INTEGER PRIMARY KEY,
  post_id       INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  position      INTEGER NOT NULL,
  type          TEXT    NOT NULL CHECK (type IN ('image', 'video', 'embed')),
  url           TEXT    NOT NULL,
  thumbnail_url TEXT,
  width         INTEGER,
  height        INTEGER,
  UNIQUE (post_id, position)
);

-- Which user's feed a post belongs to (a post can be in several feeds).
CREATE TABLE IF NOT EXISTS user_posts (
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  post_id INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  PRIMARY KEY (user_id, post_id)
);

CREATE INDEX IF NOT EXISTS idx_posts_created ON posts(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_author  ON posts(author_name);
