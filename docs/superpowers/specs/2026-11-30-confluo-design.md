# Confluo — Design

Date: 2026-12-01 (revision 5) · Course: NETW903 Project #1 "A (Social) Media Integrator" · Due: **2026-12-09**

Status: architecture and stack approved by the group (Node.js, Express, SQLite, Instagram, Mastodon). **Revision 5 replaces the SwiftUI client with a Flutter client** (group decision, 2026-12-01); the backend, database, API contract and security design are unchanged. Revision 3 added the group's mandatory and recommended improvements and the facts verified against the official docs on 2026-11-30. Revision 4 adds ten targeted corrections: endpoint-specific timeouts, operation-aware retries, an early API contract, separate cooldown and de-duplication demos, in-flight refresh protection, fixture anonymisation, honest diagnostics, stale-response protection, version validation, and main-actor UI state.

---

## 1. Intent

Confluo is a course project for a group of 4–5 students. Per the project brief and the instructor's implementation guidelines, it must:

1. let the user **log in with their social accounts** on **two platforms of the group's choice**;
2. show posts from both platforms **on one page, ordered by date/time**, with a **clear visual distinction** per platform (colour, logo);
3. let the user **filter** posts by date, author, or account;
4. let the user **refresh** the feed. We fetch **latest** posts (reverse-chronological), not "most popular", and the report must state this;
5. display **photos and videos**, not just text (text-only apps lose marks);
6. **store fetched posts in a database** (post ID, platform, content, author, timestamp, media URLs), with **no duplicates** on refresh;
7. **handle errors** (failed API calls, unavailable posts or media, no internet) without crashing;
8. be **well structured**, and every team member must be able to explain the whole thing: frontend, backend, database, and the data flow between them. Understanding is a major part of the grade.

Because NETW903 is a networking course, Confluo also **shows its own network behaviour** on a Diagnostics screen, using real measurements.

Submission: source code, a report/presentation (features, platforms, tools), and a screen-recorded demo.

## 2. Goals, non-goals, anti-goals

**Goals**
- Real login and real post retrieval from **Instagram** and **Mastodon**. This is the top priority.
- A **Node.js 24 LTS + Express 5 + SQLite** backend that does all integration work: logins, fetching, normalising, de-duplicated transactional storage, filtered and paginated queries, and diagnostics.
- A **Flutter app (Android and iOS from one Dart codebase)** as a client of that backend: pairing, account connection, merged feed, filters, refresh, photo/carousel/video display, and a Network Diagnostics screen.
- Security that holds up for a shared team deployment: device pairing, expiring and revocable sessions, no secrets in URLs, the app, logs, or git.
- `docs/ARCHITECTURE.md` and `docs/API.md` that every member can explain from. They double as report material.

**Non-goals**
- Posting, liking, commenting, or any write action on the platforms.
- Web or desktop clients (Flutter could build them, but they are not tested or demoed). Multi-user accounts: the backend serves **one team**, with **one Instagram account and one Mastodon account**.
- Meta App Review / Advanced Access, App Store release, push notifications.
- A runtime sample-data mode. Fixture data exists **only** in automated tests.
- Any platform or feature beyond this document. Optional items (§14) are attempted only once the core is done.

**Anti-goals** (failure even if it "works")
- Duplicate rows after refreshing, or posts skipped or repeated while paging.
- A crash on a network error, an expired token, a rate limit, or a broken media URL.
- Secrets or tokens in the app, in git, in URLs, in logs, or in error responses.
- Someone outside the team able to read the feed or swap the connected accounts.
- Code too clever for the team to explain. No ORMs, no extra frameworks, no microservices.
- Claiming an integration works before it has been tested against the real API.

## 3. Constraints and verified platform facts

Verified on 2026-11-30 against the official docs (URLs in §16). Items marked **[verify in Phase 2]** could not be confirmed on an official page and must be checked against the real API before code depends on them.

### Instagram API with Instagram Login (`graph.instagram.com`)
- **Account:** must be an Instagram **professional** account (Business or Creator). The Meta app must be of type **Business**.
- **Access:** Standard Access covers people with roles on the app or accounts you own or manage. That's enough for this project. The exact tester-invite flow is **[verify in Phase 2]**.
- **Authorize:** `GET https://www.instagram.com/oauth/authorize` with `client_id` (the **Instagram App ID**, which differs from the Meta App ID), `redirect_uri`, `response_type=code`, `scope=instagram_business_basic`, `state`.
  - `redirect_uri` must **exactly match** one registered under Business login settings.
  - An https redirect is assumed; the docs' example is https, but the rule is **[verify in Phase 2]**.
  - PKCE is not documented, so it is not used.
- **Callback:** `?code=…&state=…`. Strip the trailing `#_` from `code`.
  - The code is **single-use and valid for 1 hour**.
  - A cancelled login returns `error=access_denied&error_reason=user_denied&error_description=…`.
- **Code exchange:** `POST https://api.instagram.com/oauth/access_token` (form: `client_id`, `client_secret`, `grant_type=authorization_code`, `redirect_uri`, `code`).
  - Returns `data[0]` with `access_token` (short-lived, 1 h), `user_id`, and `permissions`.
- **Long-lived token:** `GET https://graph.instagram.com/access_token?grant_type=ig_exchange_token&client_secret=…&access_token=…` returns `access_token`, `token_type`, `expires_in` (≈60 days). Server-side only.
- **Refresh:** `GET https://graph.instagram.com/refresh_access_token?grant_type=ig_refresh_token&access_token=…`.
  - The token must be **≥24 h old and not expired**. The new token is valid 60 days.
  - A token that is not refreshed within 60 days cannot be refreshed; the user must log in again.
- **API version:** calls are versioned as `https://graph.instagram.com/v27.0/…` (the latest version per the docs). The version lives in one constant.
- **Profile:** `GET /v27.0/me?fields=user_id,username,name,account_type,profile_picture_url`.
- **Media:** `GET /v27.0/me/media?fields=id,caption,media_type,media_url,thumbnail_url,permalink,timestamp,username,children{media_type,media_url,thumbnail_url}`.
  - `media_type` ∈ `IMAGE | VIDEO | CAROUSEL_ALBUM`. `timestamp` is ISO 8601 UTC.
  - Paging uses a `paging.cursors` object.
  - The `children{…}` field-expansion syntax and the `limit` parameter are **[verify in Phase 2]**. The fallback is `GET /v27.0/{carousel-id}/children?fields=…` per album.
  - **`media_url` is omitted** for videos with copyrighted or licensed audio, including your own. `thumbnail_url` exists only on videos. Album children have no `permalink`.
  - CDN URLs stop working once media is deleted or expires; the exact lifetime is undocumented. So every refresh rewrites the media URLs.
- **Errors:** `{"error":{"message","type","code","error_subcode","is_transient","fbtrace_id"}}`.
  - Code 190 (invalid or expired token) and codes 4/17/32/613 (rate limits) come from the general Graph API docs and are **[verify in Phase 2]**.
  - The classifier therefore also uses HTTP status and `type=OAuthException`.
- **Rate limit:** Business Use Case limit, counted per app-user pair over a rolling 24 h. Far above our usage.

### Mastodon (`https://mastodon.social`, configurable)
- **App registration:** `POST /api/v1/apps` with `client_name`, `redirect_uris` (string or array), `scopes`, `website`.
  - Returns `client_id`, `client_secret`, `client_secret_expires_at`.
  - Mastodon only issues **confidential** clients. Apps are no longer auto-deleted (4.3+).
- **Scopes:** request the minimum: **`read:statuses profile`**.
  - `read:statuses` is required by `GET /api/v1/timelines/home`.
  - `profile` (4.3+) is enough for `GET /api/v1/accounts/verify_credentials`.
  - Fallback if the instance is older than 4.3: `read:statuses read:accounts`.
- **Authorize:** `GET /oauth/authorize` with `response_type=code`, `client_id`, `redirect_uri`, `scope`, `state`, `code_challenge`, `code_challenge_method=S256`.
  - We use **PKCE as well as the client secret** (PKCE supported since 4.3).
  - Check `/.well-known/oauth-authorization-server` (4.3+) at startup to confirm PKCE and scopes.
- **Token:** `POST /oauth/token` (`grant_type=authorization_code`, `code`, `client_id`, `client_secret`, `redirect_uri`, `code_verifier`).
  - Returns `access_token`, `token_type`, `scope`, `created_at`.
  - **Tokens never expire automatically**, and there is no refresh token.
- **Revoke:** `POST /oauth/revoke` (`client_id`, `client_secret`, `token`). Used on disconnect.
- **Home timeline:** `GET /api/v1/timelines/home?limit=40` (default 20, **max 40**). Paging uses `max_id` / `since_id` / `min_id` plus the `Link` header. **206 = "home feed is regenerating"**.
- **Status fields used:**
  - identity and author: `id`, `created_at`, `url`, `uri`, `account{id,acct,username,display_name,avatar_static}`
  - text and warnings: `content` (sanitised HTML), `spoiler_text`, `sensitive`, `visibility`
  - media and boosts: `media_attachments`, `reblog`
  - edits and deletion: `edited_at`, `text` (only on deleted statuses)
- **Content HTML:** limited, sanitised tag set (`p, br, span, a, del, pre, code, em, strong, b, i, u, ul, ol, li, blockquote`). Link text uses `span.invisible` / `span.ellipsis`. Custom emoji stay as `:shortcode:`.
- **MediaAttachment:** `type` ∈ `image | gifv | video | audio | unknown`. **`url` may be null** while processing. Also `preview_url`, `description` (alt text), `blurhash`, `meta`.
- **Rate limits:** 300 requests / 5 min per account and per IP. Headers `X-RateLimit-Limit/Remaining/Reset`, and `429` when exceeded.
- **Errors:** `{"error": "...", "error_description": "..."}`. **401** for an invalid, revoked, or missing token.

### Tooling and environment
- **Node.js 24 "Krypton"** is Maintenance LTS (since 2026-10-20, end of life 2028-04-30). The group chose it.
  - `node:sqlite` is a **release candidate from v24.15.0** and needs no flag.
  - `DatabaseSync` options include `enableForeignKeyConstraints` (default true) and `timeout` (busy timeout, v24.0+).
  - This Mac has Node **v25.9.0** (not LTS), so Node 24 is installed via `nvm`/`fnm` and pinned with `.nvmrc`.
  - Node 26 is the current Active LTS. Switching later is a one-line change, but not planned.
- **Packages** (checked with `npm view` on 2026-11-30, pinned exactly with `--save-exact`):
  - `express` 5.3.0 (Node ≥18)
  - `dotenv` 18.0.10
  - `htmlparser2` 12.0.0 (Node ≥20.19)
  - Re-checked in Task 1 and recorded in `docs/verification.md`.
- **Flutter:** not installed yet. The Homebrew cask is **Flutter 3.50.1** (stable, checked 2026-12-01): `brew install --cask flutter`, then `flutter doctor`.
  - **Android:** Android Studio, the Android SDK and the emulator are installed; Java 17 is present. Android needs no Mac, so every teammate can run the app.
  - **iOS:** Xcode is installed but not selected (`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`, once). iOS builds may also need CocoaPods (`brew install cocoapods`) for plugins that don't use Swift Package Manager yet; `flutter doctor` says so.
- **Flutter packages** (latest on pub.dev, checked 2026-12-01; pinned exactly in `pubspec.yaml`, re-checked in Task F1):
  - `flutter_secure_storage` 11.2.0: session token in the iOS Keychain / Android Keystore-backed storage
  - `flutter_web_auth_2` 6.1.0 (needs Flutter ≥3.47): the platform login sheet (iOS `ASWebAuthenticationSession`, Android Custom Tabs) with callback scheme `confluo`
  - `video_player` 2.14.1: video and looping GIFs
  - `url_launcher` 6.3.3: "Open in Instagram/Mastodon"
  - `flutter_timezone` 5.1.1: the device's IANA time zone (e.g. `Africa/Cairo`) for the feed's `tz` parameter; Dart's `DateTime.timeZoneName` only gives abbreviations
  - dev: `flutter_lints` 6.0.0
  - HTTP uses **`dart:io` `HttpClient`** directly (no `http` package), because it exposes the hooks the Diagnostics screen needs (§11).
- **HTTPS backend URL:** Cloudflare Quick Tunnels give a **new random hostname each run** (no account needed), and a stable Cloudflare hostname needs a domain on Cloudflare. Since the redirect URIs registered with Meta and Mastodon must stay fixed, we want a stable URL (§9).
- **Deadline:** 2026-12-09, 9 days from today.

## 4. Approaches and decisions (with reasoning)

| # | Decision | Alternatives considered | Why |
|---|---|---|---|
| D1 | **Flutter client** (Dart, Android + iOS) | SwiftUI (built first, then replaced); web app; React Native | Group's decision on 2026-12-01. One codebase runs on Android (no Mac needed, so every teammate can build and demo it) and iOS, which also matches the brief's "multi-platform client application". |
| D2 | **Instagram + Mastodon** | Instagram+Bluesky, Instagram+X, Reddit, YouTube, TikTok… | Both free with real OAuth login. Mastodon adds a many-author home feed and plain MP4 video. X charges per read; Reddit, TikTok and others need approval. |
| D3 | Backend does fetching + storage; the app is a thin client | App fetches directly into an on-device DB | Matches "DB connected to your backend". Tokens never reach the phone. Filters are SQL. One data path to explain. |
| D4 | Node 24 LTS + Express 5 + `node:sqlite` with hand-written parameterised SQL | ORM; Vapor; Postgres/Mongo | Fewest dependencies, nothing to host, every query readable in the code. |
| D5 | **Device pairing with one-time codes**, then expiring hashed sessions | Static shared password; no auth on our API | Stops outsiders who find the public URL. Codes are single-use; sessions can be revoked. |
| D6 | OAuth handled on the server; the app gets a **single-use handoff code**, never a token in a URL | Token in the callback URL | Removes token leakage via URLs and binds each login to the paired device that started it. |
| D7 | Mastodon: confidential client **+ PKCE**, minimal scopes | `read` scope, no PKCE | Least privilege; PKCE protects the code exchange. |
| D8 | Composite cursor `(created_at, id)` | Offset paging; `created_at` alone | No skipped or duplicated posts when timestamps tie or new posts arrive. |
| D9 | One `htmlparser2` dependency for Mastodon HTML, on the server | Regex stripping; an HTML widget in the app | Correct parsing of `invisible`/`ellipsis` spans and entities, done once on the server; the app only shows plain text. |
| D10 | Plain Flutter: `ChangeNotifier` models + `ListenableBuilder`, hand-written `fromJson`, five small plugins | Riverpod / Bloc / Provider; `json_serializable` code generation | Nothing to learn beyond Flutter itself and no generated code, so every member can explain every line. |
| D11 | Diagnostics from **recorded real measurements** (server `sync_runs` + the app's own `dart:io` timings) | Static info page | Shows real networking behaviour for a networking course. Values Dart cannot measure are shown as unavailable, never invented (§11). |

## 5. Architecture and data flow

```
┌── Flutter app (Android / iOS) ─────┐   HTTPS + Bearer session   ┌── Backend (Node 24, Express 5) ──┐     HTTPS     ┌─ Instagram Graph API v27.0
│ Pairing · Accounts · Feed ·        │ ─────────────────────────► │ auth · sessions · refresh ·      │ ────────────► │
│ Filters · Post detail · Diagnostics│ ◄───────────────────────── │ feed · diagnostics               │ ◄──────────── └─ Mastodon REST API
│ Secure storage: session token only │      JSON (docs/API.md)    │        │ parameterised SQL       │
└────────────────────────────────────┘                            │        ▼                         │
          ▲  media bytes (images/video) fetched directly           │   SQLite (WAL, FKs on)           │
          └──────────── from platform CDNs ───────────────────────┘└──────────────────────────────────┘
```

1. **Pair:** a team member runs `npm run pair` on the backend and gets an 8-character code valid for 10 minutes. They enter it in the app, which calls `POST /api/pair`. The backend returns a session token, which the app keeps in secure storage (iOS Keychain / Android Keystore).
2. **Connect a platform:** the app calls `POST /api/connect/{platform}/start` (authenticated) and gets an `authorize_url`. It opens that URL in the system login sheet (`flutter_web_auth_2`: `ASWebAuthenticationSession` on iOS, Custom Tabs on Android). The platform redirects to the backend's https callback. The backend exchanges the code and holds the result in a *pending connection*. It then redirects to `confluo://connect/done?handoff=<one-time code>`. The app calls `POST /api/connect/complete` (authenticated, code in the JSON body), and the backend promotes the pending connection to the `accounts` table.
3. **Refresh:** `POST /api/refresh`. Under a lock and cooldown, the backend fetches the latest posts from each connected platform with timeouts. It normalises them to one shape and upserts each platform in its own transaction. Each platform's measurements are recorded in `sync_runs`.
4. **Read:** `GET /api/feed?…` runs one parameterised query over posts from currently connected accounts. It returns posts with nested media, newest first, and a `next_cursor`.
5. **Render:** the app shows cards. Images and videos load straight from the platform CDNs using the stored URLs.
6. **Diagnose:** `GET /api/diagnostics` returns server-side measurements, merged in the app with its own measurements of app↔backend calls.

## 6. Repository layout

```
Confluo/
  .gitignore                    .env, *.db, *.db-wal, *.db-shm, data/, app/config/app.json, build/, .dart_tool/, node_modules
  server/
    .nvmrc                      24
    package.json                "engines": { "node": ">=24.15 <25" }, "type": "module"
    package-lock.json           committed
    .env.example
    src/
      index.js                  Express app wiring, error handler
      config.js                 reads and validates env; fails fast on missing values
      db/
        db.js                   opens DatabaseSync, pragmas, migrations, transaction helper
        schema.sql
      security/
        tokens.js               random tokens, SHA-256 hashing, PKCE helpers
        sessions.js             requireSession middleware, expiry, revocation
        pairing.js              one-time pairing codes
      auth/
        connect.js              /api/connect/* + /oauth/*/callback (shared flow)
        instagram-oauth.js      Instagram-specific URLs and exchanges
        mastodon-oauth.js       app registration, PKCE, exchange, revoke
      platforms/
        http.js                 fetch with timeout, metrics capture, error classification
        instagram.js            fetchLatest() + normalise → Post
        mastodon.js             fetchLatest() + normalise → Post (uses html.js)
        html.js                 Mastodon HTML → plain text + links
      services/
        refresh.js              lock, cooldown, per-platform transactional upsert, sync_runs
        feed.js                 filtered, cursor-paginated query
      routes/
        api.js                  /api/* routes
      logging.js                redacting logger
    scripts/
      pair.js                   npm run pair
      sessions.js               npm run sessions -- list | revoke <id> | revoke-all
    test/                       node:test, fixtures/*.json (sanitised real responses)
  app/                          Flutter project (package name: confluo)
    pubspec.yaml / pubspec.lock pinned packages (lock file committed)
    analysis_options.yaml       flutter_lints
    config/app.example.json     {"API_BASE_URL": "https://…"}; real app.json is git-ignored
    lib/
      main.dart                 builds AppEnvironment, runs the app
      app/                      app_config.dart, app_environment.dart, root_view.dart (pairing gate + tabs)
      models/                   post.dart, account.dart, refresh_result.dart, diagnostics.dart, feed_query.dart
      networking/               api_client.dart, api_error.dart, request_metric.dart, metrics_store.dart, token_store.dart
      features/{pairing,accounts,feed,filters,post_detail,diagnostics}/   one folder per screen: model + widgets
      shared/                   platform_style.dart, media/ (image, carousel, video, gif, unavailable), avatar.dart
    test/                       flutter_test unit + widget tests; fixtures/ copied from docs/API.md
    android/ ios/               generated platform folders (callback scheme + permissions edited by hand)
  docs/
    API.md                      API contracts (drafted before app work starts)
    ARCHITECTURE.md             data flow, DB, sequence diagrams, decisions
    superpowers/specs/2026-11-30-confluo-design.md (this file)
```

## 7. Database (SQLite via `node:sqlite`)

### Connection setup
- `new DatabaseSync(DB_PATH, { enableForeignKeyConstraints: true, timeout: 5000 })`
- Then `PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000; PRAGMA synchronous = NORMAL;`
  - The foreign-key and busy-timeout pragmas are set explicitly even though the options cover them. That makes the setup visible in one place.
- On startup, `PRAGMA foreign_keys` and `PRAGMA journal_mode` are read back and logged.
- A `user_version`-based migration runner applies `schema.sql`.

### Schema

```sql
-- Pairing and sessions ---------------------------------------------------
CREATE TABLE pairing_codes (
  id           INTEGER PRIMARY KEY,
  code_hash    TEXT NOT NULL UNIQUE,              -- SHA-256 of the code; plaintext never stored
  expires_at   TEXT NOT NULL,                     -- created + 10 min
  used_at      TEXT,
  created_at   TEXT NOT NULL
);

CREATE TABLE sessions (
  id           INTEGER PRIMARY KEY,
  token_hash   TEXT NOT NULL UNIQUE,              -- SHA-256 of the 256-bit bearer token
  device_name  TEXT NOT NULL,
  created_at   TEXT NOT NULL,
  last_used_at TEXT NOT NULL,
  expires_at   TEXT NOT NULL,                     -- created + 30 days (absolute)
  revoked_at   TEXT
);

-- OAuth in-flight state ---------------------------------------------------
CREATE TABLE oauth_states (
  state          TEXT PRIMARY KEY,                -- 256-bit random, URL-safe
  platform       TEXT NOT NULL CHECK (platform IN ('instagram','mastodon')),
  session_id     INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  code_verifier  TEXT,                            -- PKCE (Mastodon only)
  expires_at     TEXT NOT NULL,                   -- created + 10 min
  used_at        TEXT,
  created_at     TEXT NOT NULL
);

CREATE TABLE pending_connections (                -- result of a callback, waiting for the app to claim it
  id               INTEGER PRIMARY KEY,
  handoff_hash     TEXT NOT NULL UNIQUE,          -- SHA-256 of the one-time handoff code
  session_id       INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  platform         TEXT NOT NULL,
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

CREATE TABLE mastodon_apps (
  instance      TEXT NOT NULL,
  redirect_uri  TEXT NOT NULL,
  client_id     TEXT NOT NULL,
  client_secret TEXT NOT NULL,
  scopes        TEXT NOT NULL,
  created_at    TEXT NOT NULL,
  PRIMARY KEY (instance, redirect_uri)            -- re-register automatically if the URL changes
);

-- Connected accounts and content ------------------------------------------
CREATE TABLE accounts (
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

CREATE TABLE posts (
  id                INTEGER PRIMARY KEY,
  account_id        INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  platform          TEXT NOT NULL,
  platform_post_id  TEXT NOT NULL,
  author_id         TEXT NOT NULL,
  author_handle     TEXT NOT NULL,
  author_name       TEXT,
  author_avatar_url TEXT,
  content_text      TEXT,                         -- plain text (Mastodon HTML parsed)
  content_warning   TEXT,                         -- Mastodon spoiler_text, else NULL
  is_sensitive      INTEGER NOT NULL DEFAULT 0,   -- Mastodon `sensitive`
  boosted_by        TEXT,                         -- Mastodon booster handle
  permalink         TEXT,
  created_at        TEXT NOT NULL,                -- ISO 8601 UTC, 'YYYY-MM-DDTHH:MM:SS.sssZ' (sortable)
  edited_at         TEXT,
  first_fetched_at  TEXT NOT NULL,
  last_fetched_at   TEXT NOT NULL,
  UNIQUE (account_id, platform_post_id)           -- no duplicates; scoped to the connected account
);
CREATE INDEX posts_feed_order ON posts (created_at DESC, id DESC);
CREATE INDEX posts_author     ON posts (platform, author_id);

CREATE TABLE media (
  id          INTEGER PRIMARY KEY,
  post_id     INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  position    INTEGER NOT NULL,                   -- carousel order
  type        TEXT NOT NULL CHECK (type IN ('image','video','gif')),
  url         TEXT,                               -- NULL = unavailable (IG copyrighted audio, Mastodon processing)
  preview_url TEXT,
  alt_text    TEXT,
  UNIQUE (post_id, position)
);

-- Diagnostics --------------------------------------------------------------
CREATE TABLE sync_runs (
  id             INTEGER PRIMARY KEY,
  platform       TEXT NOT NULL,
  started_at     TEXT NOT NULL,
  finished_at    TEXT,
  outcome        TEXT NOT NULL CHECK (outcome IN ('success','partial','error','skipped')),
  endpoint       TEXT,                            -- method + host + path of the last request; no query string
  attempts       INTEGER,                         -- requests made incl. retries
  http_status    INTEGER,                         -- NULL = no HTTP response (timeout / network error)
  latency_ms     INTEGER,                         -- wall time of the whole platform fetch incl. retries; NULL if not measured
  response_bytes INTEGER,                         -- bytes of the bodies received; NULL if none received
  fetched_count  INTEGER,
  inserted_count INTEGER,
  updated_count  INTEGER,
  skipped_count  INTEGER,                         -- posts dropped by normaliser validation
  error_code     TEXT,                            -- see §8.6 error codes
  error_message  TEXT                             -- sanitised, human-readable
);
CREATE INDEX sync_runs_recent ON sync_runs (platform, started_at DESC);
```

### Data rules
- **No duplicates:** `INSERT … ON CONFLICT(account_id, platform_post_id) DO UPDATE SET …, last_fetched_at = excluded.last_fetched_at RETURNING id, (first_fetched_at = last_fetched_at) AS inserted`. Counts come from this statement, not from guesses.
- **Transactional upserts:** per platform, `BEGIN IMMEDIATE` → upsert every post → for each post, `DELETE FROM media WHERE post_id = ?` then insert its media → `UPDATE accounts SET last_synced_at` → `COMMIT`. Any error triggers `ROLLBACK`, so a platform's batch lands fully or not at all. `sync_runs` is written outside that transaction, so failures are still recorded.
- **Media URLs** are rewritten on every refresh, because Instagram CDN URLs go stale.
- **Reconnecting a different account:** when `/api/connect/complete` brings a `platform_user_id` different from the current account on that platform, one transaction does `DELETE FROM accounts WHERE platform = ?`. That cascades to that account's posts and media. It then inserts the new account. Reconnecting the **same** account updates the token in place and keeps its posts. The feed query also joins `accounts`, so orphaned data can never be shown.
- **Disconnect:** Mastodon tokens are revoked upstream (`POST /oauth/revoke`, best effort), then the account row is deleted (cascade). Instagram has no documented revoke endpoint, so its row is deleted locally.
- **Deleted upstream:** posts that vanish upstream stay stored. Their media may later fail to load, and the app shows a placeholder.
- **Every SQL statement is parameterised** (`db.prepare(sql).run/get/all` with named parameters). List filters bind a JSON array and use `json_each(:platforms)` / `json_each(:authors)`, so no SQL is built from strings. A grep check in CI/tests fails the build if a template literal appears inside `prepare(`.
- **Cleanup:** on startup and hourly, delete expired or used `pairing_codes`, `oauth_states` and `pending_connections`, and `sync_runs` older than 7 days.

## 8. Authentication and security

### 8.1 Device pairing (team gate)
1. A team member with backend access runs `npm run pair -- --device "Ali's iPhone"`.
   - It prints an 8-character code (Crockford base32, e.g. `7KQ4-MZ2D`) valid for **10 minutes, single-use**.
   - Only its SHA-256 hash is stored.
2. The app's first screen asks for the backend URL (prefilled from config) and the code, then calls `POST /api/pair { code, device_name }`.
3. The backend checks the hash, expiry and unused state. It marks the code used and creates a session with a 256-bit random token, storing only the hash. It returns `{ session_token, expires_at }` **in the response body**.
4. Failed pair attempts are rate-limited (5 per 15 min per IP, in-memory) and logged without the code.

### 8.2 Sessions
- `Authorization: Bearer <token>` on every `/api/*` route except `/api/pair` and `/health`.
- Lookup is by `SHA-256(token)`. The request is rejected if the session is revoked or past `expires_at` (30 days absolute). `last_used_at` is updated at most once per minute.
- **Revocation:**
  - `POST /api/session/logout` revokes the caller's session.
  - `npm run sessions -- list | revoke <id> | revoke-all` runs on the backend.
- The app stores the token **only in secure storage** (`flutter_secure_storage`: iOS Keychain with `first_unlock_this_device`, Android Keystore-backed). On any 401 it deletes the token and returns to Pairing.
- **Session tokens never appear in a URL**: not in query strings, not in callbacks, not in logs.

### 8.3 Connecting a platform (both platforms, same shape)

```
App                         Backend                                    Platform
 │ POST /api/connect/{p}/start  (Bearer)                                  │
 │──────────────────────────►│ create oauth_states{state, session_id,     │
 │                           │   PKCE verifier (Mastodon), exp 10 min}    │
 │ ◄── { authorize_url } ────│                                            │
 │ FlutterWebAuth2.authenticate(url, callbackUrlScheme "confluo")          │
 │──────────────────────────────────────────────────────────────────────►│ user logs in & consents
 │                           │ ◄── GET /oauth/{p}/callback?code&state ────│
 │                           │ validate state: exists, platform matches,  │
 │                           │   not used, not expired → mark used        │
 │                           │ exchange code (+secret, +PKCE) ───────────►│
 │                           │ ◄── token; fetch profile ──────────────────│
 │                           │ store pending_connections{handoff_hash,    │
 │                           │   session_id, token…, exp 2 min}           │
 │ ◄── 302 confluo://connect/done?handoff=<one-time code> ────────────────│
 │ POST /api/connect/complete { handoff }  (Bearer, HTTPS body)           │
 │──────────────────────────►│ handoff hash matches, unused, unexpired,   │
 │                           │   AND session_id == caller's session       │
 │                           │ → upsert accounts (reconnect rule §7)      │
 │ ◄── { account } ──────────│                                            │
```

- The handoff code is 256-bit random, **single-use, valid 2 minutes, bound to the session that started the flow**. It grants nothing by itself: it can only be redeemed with that same session's Bearer token, over HTTPS, in a POST body.
- The `confluo://` URL never carries a platform token or a session token.
- **Callback errors** (user cancelled, bad or expired state, exchange failure) redirect to `confluo://connect/done?error=<code>`. The code is one of `cancelled | expired | failed`, with no details. Details go to the server log, sanitised.
- **Instagram specifics:**
  - After the exchange, immediately swap the short-lived token for a long-lived one and fetch the profile.
  - Refresh the token during a sync when it is **≥24 h old and expires within 7 days**.
  - On an auth error, set `status='reauth_required'`.
- **Mastodon specifics:**
  - Registration (`/api/v1/apps`) is lazy and cached in `mastodon_apps`, keyed by instance + redirect URI.
  - PKCE uses S256, with the verifier stored in `oauth_states`.
  - Scopes are `read:statuses profile`.

### 8.4 Secrets, git, logs
- **Backend `.env`** (git-ignored): `IG_APP_ID`, `IG_APP_SECRET`, `MASTODON_INSTANCE`, `PUBLIC_URL`, `PORT`, `DB_PATH`, `LOG_LEVEL`. `config.js` refuses to start if any are missing or `PUBLIC_URL` is not https.
- **`app/config/app.json`** (git-ignored, passed with `--dart-define-from-file`) holds only `API_BASE_URL`. No secrets ship in the app.
- **`.gitignore`** covers `.env*` (except `.env.example`), `*.db`, `*.db-wal`, `*.db-shm`, `data/`, `app/config/app.json`, `node_modules/`, and Flutter's `build/`, `.dart_tool/`, `.flutter-plugins*`, `*.iml`, `ios/Pods/`, `android/local.properties`.
- A pre-commit check (a simple script, run in tests) fails if a `.env` file or a `.db` file is tracked.
- **Logging:** a small `logging.js` redacts keys matching `/token|secret|code|password|authorization|handoff|state/i` in objects, and strips query strings from logged URLs. Upstream error bodies are logged only after redaction.
- **Error responses** to the app use the shape `{ "error": { "code", "message" } }` with fixed, safe messages. They never include stack traces, upstream bodies, SQL, or tokens. Express runs with `x-powered-by` off and a 100 kB JSON body limit.
- **Transport:** the backend is reached only via https (`PUBLIC_URL`). `AppConfig` rejects a non-https `API_BASE_URL`; Android cleartext traffic stays disabled (no `usesCleartextTraffic`, no network-security-config exceptions) and iOS App Transport Security has no exceptions.

### 8.5 Refresh concurrency and cooldown
- **Single-flight:** if a refresh is running, `POST /api/refresh` waits for **the same** in-flight promise and returns its result. It doesn't start a second one.
- **Cooldown:** within 30 s of the last finished refresh, it returns `429 { error: { code: "refresh_cooldown", retry_after_s } }`. The app shows "Updated just now" instead of an error.
- Platforms are fetched **concurrently**, but upserted **sequentially**, each in its own transaction, so they never contend for SQLite's write lock.
- **Time budget:** the whole refresh has a **45 s deadline**. Each platform's requests share it, and a request never outlives it. A platform that runs out of budget is recorded as `timeout`.
- **Client timeouts:** the app uses **60 s for `POST /api/refresh`** (longer than the server's 45 s budget, so the app always gets the server's answer) and **15 s for every other request**.

### 8.6 Upstream error handling (per platform, never fatal)

| Situation | Detection | Result |
|---|---|---|
| Timeout | `AbortSignal.timeout(10_000)` per request | `timeout`; retry per the policy below; other platform unaffected |
| Network failure (DNS, TLS, reset) | fetch throws | `network`; retry per the policy below |
| Expired/invalid token | IG: HTTP 400/401 with `OAuthException` (code 190 to confirm); Mastodon: 401 | `auth_expired`; `accounts.status='reauth_required'`; no retry |
| Rate limited | HTTP 429; IG codes 4/17/32/613 (to confirm); Mastodon `X-RateLimit-Remaining: 0` | `rate_limited` with reset time if known; no retry |
| Mastodon feed regenerating | HTTP 206 | `partial`; store what came back; note it in diagnostics |
| Upstream 5xx | status ≥500 | `upstream_error`; retry per the policy below |
| Account disconnected or replaced while its fetch was running | re-check inside the commit transaction (§8.7) | `account_changed`; fetched posts discarded; outcome `skipped` |
| Malformed/unexpected payload | normaliser validation | Skip that post, count it in `sync_runs.skipped_count`; keep the rest |
| Missing media URL | `media_url` absent / `url` null | Store media with `url NULL` + `preview_url`; app shows thumbnail + "Open in Instagram/Mastodon" (https links only) |

**Retry policy (operation-aware).** `httpRequest` never retries unless the caller asks.
- **One retry, after 1 s, on timeout, network error or 5xx:** idempotent reads only.
  - Instagram `GET /me`, `GET /me/media`, `GET /{id}/children`
  - Mastodon `GET /api/v1/timelines/home`, `GET /api/v1/accounts/verify_credentials`, `GET /.well-known/oauth-authorization-server`
- **Never retried:**
  - authorization-code exchanges (Instagram `POST /oauth/access_token`, Mastodon `POST /oauth/token`), because codes are single-use
  - the Instagram short→long-lived exchange and `refresh_access_token`
  - Mastodon `POST /api/v1/apps` and `POST /oauth/revoke`
- A retry is skipped if it would exceed the refresh deadline.

A failure on one platform **never discards the other platform's results**. `/api/refresh` always returns 200 with per-platform outcomes, unless the caller is unauthenticated or in cooldown.

### 8.7 In-flight refresh protection
A refresh snapshots each connected account (`id`, `platform_user_id`) before fetching. Inside the platform's commit transaction, it re-reads `SELECT 1 FROM accounts WHERE id = :id AND platform_user_id = :puid`.
- If the row is gone (disconnected) or belongs to a different user (replaced), the fetched posts are **discarded** and the run is recorded as `skipped / account_changed`.
- Because the check and the writes are in one `BEGIN IMMEDIATE` transaction, a disconnect cannot interleave between the check and the insert.
- A token refreshed during the run is written only if the same check passes.

## 9. Backend URL (stable HTTPS)

Preferred, in order:
1. **ngrok's free static domain:** the backend runs on a team laptop, `ngrok http --url=<static>.ngrok-free.app 3000`, and the SQLite file stays local. The free-tier static domain is **[verify during Phase 1]**.
2. A Cloudflare named tunnel, **if** a team member owns a domain on Cloudflare.
3. Fallback: a Cloudflare Quick Tunnel. Its URL changes every run, so `PUBLIC_URL`, the Meta redirect URI and the app's `API_BASE_URL` must all be updated together. Mastodon re-registers automatically (§7).

Free hosting platforms with ephemeral disks are **not** used: the SQLite file would vanish on redeploy.

## 10. API contracts (`docs/API.md`: drafted in Phase 1, finalised after Phase 2's real-API checks)

Conventions:
- JSON, UTF-8. Times are ISO 8601 UTC strings. IDs are strings.
- Errors use `{ "error": { "code": string, "message": string } }`.
- Auth is `Authorization: Bearer <session_token>`. `401 unauthenticated` covers a missing, expired, or revoked session.

| Method & path | Auth | Request | Success response |
|---|---|---|---|
| `GET /health` | – | – | `200 { "status": "ok", "version": "1.0.0" }` |
| `POST /api/pair` | – | `{ "code": "7KQ4MZ2D", "device_name": "Ali's iPhone" }` | `201 { "session_token": "…", "expires_at": "…" }` · `400 invalid_code` · `429 too_many_attempts` |
| `POST /api/session/logout` | ✓ | – | `204` |
| `GET /api/accounts` | ✓ | – | `200 { "accounts": [Account] }` (0–2 items) |
| `POST /api/connect/{platform}/start` | ✓ | – | `200 { "authorize_url": "https://…" }` · `404 unknown_platform` |
| `GET /oauth/{platform}/callback` | (state) | platform query params | `302 confluo://connect/done?handoff=…` or `?error=cancelled\|expired\|failed` |
| `POST /api/connect/complete` | ✓ | `{ "handoff": "…" }` | `200 { "account": Account, "replaced_previous": bool }` · `400 invalid_handoff` |
| `DELETE /api/accounts/{platform}` | ✓ | – | `204` · `404 not_connected` |
| `POST /api/refresh` | ✓ | – | `200 RefreshResult` · `429 refresh_cooldown { retry_after_s }` |
| `GET /api/feed` | ✓ | query: `from`, `to` (ISO dates, inclusive, interpreted in the `tz` IANA zone, default UTC), `platforms` (csv), `authors` (csv of `platform:author_id`), `limit` (1–100, default 30), `cursor` (opaque) | `200 { "posts": [Post], "next_cursor": string\|null }` · `400 invalid_filter` |
| `GET /api/authors` | ✓ | – | `200 { "authors": [{ "platform", "author_id", "handle", "name", "avatar_url", "post_count" }] }` |
| `GET /api/diagnostics` | ✓ | – | `200 Diagnostics` |

```jsonc
// Account
{ "platform": "mastodon", "handle": "@confluo@mastodon.social", "display_name": "Confluo Team",
  "avatar_url": "https://…", "status": "ok", "last_synced_at": "2026-12-03T10:15:02.120Z",
  "token_expires_at": null }

// Post
{ "id": "1842", "platform": "instagram", "platform_post_id": "17900000000000000",
  "author": { "id": "1789…", "handle": "confluo_demo", "name": "Confluo", "avatar_url": "https://…" },
  "text": "Sunset at the GUC", "content_warning": null, "sensitive": false, "boosted_by": null,
  "permalink": "https://www.instagram.com/p/…", "created_at": "2026-12-02T18:04:11.000Z", "edited_at": null,
  "media": [ { "type": "video", "url": null, "preview_url": "https://…", "alt_text": null } ] }

// RefreshResult
{ "started_at": "…", "finished_at": "…",
  "platforms": [
    { "platform": "instagram", "outcome": "success", "fetched": 25, "inserted": 3, "updated": 22, "skipped": 0,
      "http_status": 200, "latency_ms": 412, "response_bytes": 18234, "error": null },
    { "platform": "mastodon", "outcome": "error", "fetched": 0, "inserted": 0, "updated": 0, "skipped": 0,
      "http_status": 401, "latency_ms": 96, "response_bytes": 54,
      "error": { "code": "auth_expired", "message": "Mastodon login expired. Reconnect the account." } } ] }

// Diagnostics
{ "server_time": "…", "db": { "total_posts": 312, "posts_by_platform": { "instagram": 41, "mastodon": 271 },
                              "journal_mode": "wal", "foreign_keys": true },
  "platforms": [ { "platform": "instagram", "connected": true, "status": "ok", "last_synced_at": "…",
                   "recent_runs": [ { "started_at": "…", "endpoint": "GET graph.instagram.com/v27.0/me/media",
                                      "outcome": "success", "attempts": 1, "http_status": 200, "latency_ms": 412,
                                      "response_bytes": 18234, "fetched": 25, "inserted": 3, "updated": 22,
                                      "error": null } ] } ] }
```

**Feed query** (one statement, parameterised; the cursor decodes to `(created_at, id)`):

```sql
SELECT p.* FROM posts p JOIN accounts a ON a.id = p.account_id
WHERE (:from IS NULL OR p.created_at >= :from)
  AND (:to   IS NULL OR p.created_at <  :to_exclusive)
  AND (:platforms IS NULL OR p.platform IN (SELECT value FROM json_each(:platforms)))
  AND (:authors   IS NULL OR (p.platform || ':' || p.author_id) IN (SELECT value FROM json_each(:authors)))
  AND (:c_created IS NULL OR p.created_at < :c_created OR (p.created_at = :c_created AND p.id < :c_id))
ORDER BY p.created_at DESC, p.id DESC
LIMIT :limit_plus_one;
```

Media for the returned posts is fetched in a second query (`WHERE post_id IN (SELECT value FROM json_each(:ids)) ORDER BY post_id, position`). Fetching `limit+1` rows tells us whether a `next_cursor` exists.

## 11. Flutter app (Android + iOS; Dart; five small plugins)

- **Structure (deliberately plain, so every member can explain it):**
  - `ApiClient` wraps one `dart:io` `HttpClient`. Requests time out after **15 s**, except `POST /api/refresh` at **60 s** (§8.5). The session token is sent only as `Authorization: Bearer …`.
  - Models are immutable Dart classes with **hand-written `fromJson`** mirroring `docs/API.md`. Every field the contract marks nullable (e.g. `text`, `permalink`, `author.name`, `media.url`) is nullable in Dart, so one post with a missing value can never break a whole feed page.
  - Each screen has a **`ChangeNotifier` model** (`SessionModel`, `AccountsModel`, `FeedModel`, `FiltersState`, `DiagnosticsModel`) and widgets that rebuild with `ListenableBuilder`. No Riverpod/Bloc/Provider, no code generation.
  - **UI state is changed only on the main (UI) isolate:** the app starts no isolates; models change fields and call `notifyListeners()` only inside their own methods, after an `await` has returned to the event loop. This is the Dart equivalent of the earlier "main actor" rule.
  - **Stale-response guard:** `FeedModel` stamps each load (first page, next page, refresh-then-reload) with a **generation number**. Dart futures can't be cancelled, so a response is simply **ignored** unless its generation is still current. An older response can never overwrite a newer feed, and a page-2 response for old filters is never appended. Only one next-page load runs at a time.
  - `TokenStore` wraps `flutter_secure_storage`.
- **Navigation:** a `Scaffold` with a Material 3 `NavigationBar`: **Feed**, **Accounts**, **Diagnostics**. Pairing fills the screen until a session exists.
- **Feed:**
  - A `ListView.builder` of cards, newest first, with `RefreshIndicator` (pull-to-refresh) and infinite scroll via `next_cursor` (load when one of the last 5 cards is built).
  - Each card has a platform **logo + accent colour** (Instagram magenta→orange gradient, Mastodon indigo; the logos are simple drawn badges, not downloaded trademark artwork), author avatar/name/handle, relative time, "Boosted by …", text, and media.
  - A banner shows each platform's refresh error (e.g. "Mastodon: login expired · Reconnect"); `account_changed` is silent.
- **Content warnings and sensitive media:**
  - Posts with `content_warning` show only the warning plus a "Show more" button.
  - Media with `sensitive=true` is blurred (`ImageFiltered`), labelled "Sensitive content · Tap to show".
  - Both reset when the app restarts.
- **Media:**
  - Images use `Image.network` with `loadingBuilder` and `errorBuilder` placeholders.
  - Carousels use a `PageView` with a dot indicator.
  - Video uses `video_player`: tap to play, **one active player at a time** (a small `PlaybackCoordinator`), controllers disposed when cards scroll away.
  - `gif` (silent looping MP4) uses `video_player` with `setLooping(true)` and volume 0.
  - `url == null` shows the preview image with an "Open in Instagram/Mastodon" button.
  - **External links open only if they are `https`** (`safeExternalUrl`), via `url_launcher`; otherwise the button is hidden.
  - Alt text becomes the `Semantics` label.
- **Filters sheet** (modal bottom sheet):
  - Date range: All / Today / Last 7 days / Custom (`showDateRangePicker`).
  - Account/platform toggles, labelled "Instagram · @handle" and "Mastodon · @handle"; both off is not allowed.
  - Authors: a searchable multi-select from `/api/authors`.
  - The filter button shows a `Badge` with the active-filter count. Filters are sent to `/api/feed` with the device's IANA time zone (`flutter_timezone`); nothing is filtered on the phone.
- **Accounts:**
  - Connect/Reconnect/Disconnect per platform, with status and "Last synced 3 min ago".
  - Login uses `FlutterWebAuth2.authenticate(url: authorize_url, callbackUrlScheme: 'confluo')`. A user cancel (`PlatformException` code `CANCELED`) is silent. On Android the `confluo://` callback is registered with the plugin's `CallbackActivity` intent filter in `AndroidManifest.xml`.
  - A "Sign out this device" button.
- **Network Diagnostics** (all values measured, nothing hard-coded):
  - *Backend → platforms* (from `/api/diagnostics`): for each platform, endpoint (method + host + path, no query), last HTTP status, latency, response size, attempts, posts fetched/inserted/updated, last successful sync, and the last error. Also total stored posts, posts per platform, and DB mode.
  - *App → backend* (measured by `ApiClient` for the last 20 requests): method + path, status (or the error), **total latency**, **time to first byte** (until the response headers arrive), **connection setup** (DNS + TCP + TLS together, timed through `HttpClient.connectionFactory`), **reused connection** (the factory wasn't called because keep-alive reused a socket), **response bytes**, and protocol.
  - **Measured vs unavailable:**
    - `dart:io` does not expose separate DNS, TCP-connect and TLS times, so those three show "—" (*not measured by Dart*) and the combined connection-setup time is shown instead. Nothing is ever shown as 0 when it wasn't measured.
    - A reused connection shows "reused" for connection setup.
    - `dart:io`'s `HttpClient` speaks **HTTP/1.1** only, so the protocol is shown as HTTP/1.1 (a known fact of the client, stated in the report, not a guess).
    - **Failed requests** (no response) still get a row with the error and no status.
    - Server-side runs show `attempts`. `partial` (Mastodon 206) is shown as such, and NULL server values show as "—".
  - Pull to refresh re-queries everything.
- **Errors:**
  - `SocketException` / `HandshakeException` / timeouts show an offline banner with Retry, and the current feed stays visible. "Backend unreachable" (connection refused, host lookup failed) **keeps the session**; only a real HTTP 401 deletes the token and returns to Pairing.
  - A 429 cooldown shows "Up to date".
  - Unexpected JSON shows a generic message and is logged with `debugPrint` (never the token).
  - No `!` on values that came from the network.
- **Look:** Material 3 with `ColorScheme.fromSeed`, light and dark themes, system text scaling respected, `Icons`/`Symbols` for chrome, and the two platform badges.

## 12. Configuration

| Where | File | Committed | Contents |
|---|---|---|---|
| Backend | `server/.env` | no | `IG_APP_ID`, `IG_APP_SECRET`, `MASTODON_INSTANCE=https://mastodon.social`, `PUBLIC_URL=https://…`, `PORT=3000`, `DB_PATH=./data/confluo.db`, `LOG_LEVEL=info` |
| Backend | `server/.env.example` | yes | same keys, placeholder values |
| Backend | `server/.nvmrc`, `package.json` `engines`, `package-lock.json` | yes | Node `24` / `>=24.15 <25` |
| App | `app/config/app.json` | no | `{"API_BASE_URL": "https://<backend>"}`, passed with `flutter run --dart-define-from-file=config/app.json` |
| App | `app/config/app.example.json` | yes | placeholder |
| App | `app/pubspec.yaml`, `pubspec.lock` | yes | exact plugin versions (§3) |
| App | `android/app/src/main/AndroidManifest.xml` | yes | `INTERNET` permission, `CallbackActivity` intent filter for scheme `confluo` |
| Meta App Dashboard | – | – | Redirect URI `${PUBLIC_URL}/oauth/instagram/callback`; Instagram tester role for the team account |

Backend runtime dependencies: `express`, `dotenv`, `htmlparser2`; dev: none beyond Node's built-in `node:test`. App dependencies: the five plugins in §3 plus `flutter_lints`.

## 13. Testing

All automated tests use **fixtures**: real API responses captured in Phase 2 and **anonymised before commit**. The anonymiser:
- keeps the JSON structure and field types
- replaces IDs (consistently), usernames, names, captions/content text and avatars
- replaces media/permalink URLs with `https://media.example.invalid/…`
- removes tokens

A secret-scanning test fails on credential-shaped values but accepts known placeholders (`REDACTED`, `example`, `.invalid`, `test-`). Nothing in the running app uses sample data.

**Backend (`node --test`)**
- Normalisers (from fixtures):
  - Instagram: image, video with `media_url`, video without `media_url` (copyrighted audio), carousel.
  - Mastodon: plain post, boost, content warning + sensitive media, `gifv`, `url: null` media.
  - HTML parsing: paragraphs → blank lines, `<br>` → newline, `invisible` spans dropped, `ellipsis` → "…", entities decoded, mentions/hashtags kept as text.
- Upsert: running the same refresh twice gives `inserted 0` the second time and the same row counts. Changed captions update in place. Media are replaced.
- Transactions: a forced failure mid-batch rolls back that platform completely, while the other platform's rows commit.
- Reconnect a different account: the old posts are gone and the feed is empty for the old account. Same account reconnect keeps the posts.
- Pagination: 7 posts with identical `created_at`, paged with `limit=2`, return all 7 exactly once in order.
- Filters: date bounds in a time zone, platforms, authors, combinations; and SQL-injection strings as filter values return no error and no leak.
- Auth:
  - pairing codes: expired, reused, wrong
  - sessions: expired, revoked
  - state: expired, reused, wrong platform
  - handoff: wrong session, reused, expired
  - session tokens never appear in any `Location` header
- Refresh:
  - concurrent calls share one run
  - an **immediate** second call gets 429 cooldown
  - a **separate** test refreshes again after the cooldown and asserts `inserted 0`
  - a timeout on one platform keeps the other platform's results
  - disconnecting or replacing an account during its fetch commits nothing for it (`account_changed`)
  - the 45 s budget is enforced
- Retries: code exchanges, app registration and revocation are never retried; idempotent reads are retried once.
- Fixtures: anonymiser output contains no original IDs, names or CDN hosts. The secret scanner flags a realistic token and passes placeholders.
- Logging: the redactor removes tokens, secrets, codes and query strings.
- Repo hygiene: no tracked `.env`/`.db` files; no template literals inside `prepare(`.

**App (`flutter test`: unit + widget tests)**
- Decoding every `docs/API.md` example, **plus a post whose nullable fields (`text`, `permalink`, `author.name`, media `url`) are all `null`**.
- Filter → query parameters (local day in `Africa/Cairo`, last 7 days inclusive), and cursor round-trip.
- `ApiClient` against a **real local `HttpServer`** (from `dart:io`, started inside the test): Bearer header sent and never in the URL; error mapping (offline/unreachable, 401, 429 cooldown, 5xx, bad JSON); refresh uses a 60 s timeout and others 15 s.
- `FeedModel` races with a fake API whose responses the test completes in any order (`Completer`s): filter change while page 2 is loading, out-of-order filter responses, refresh during a filter change, only one next-page load at a time.
- Metrics: a first request records connection setup, a second request on the same keep-alive connection records "reused", a failed request records the error and no status, and DNS/TLS are always "unavailable", never 0.
- `safeExternalUrl` accepts only https.
- Widget tests: a feed card shows the platform badge, a CW post hides its text until "Show more", a sensitive image is blurred, an `url == null` video shows the "Open in…" button.
- Token store save/load/delete through a fake secure-storage backend.

**Manual (scripted checklist in `docs/DEMO.md`)**
- Real pairing, both real logins, real refresh, filters, video playback, a content-warning post.
- Cooldown and de-duplication are shown **separately**: an immediate second refresh shows "Up to date"; a refresh after 30 s shows `inserted 0` in Diagnostics.
- Airplane mode, killing the backend mid-refresh, disconnect/reconnect.
- Diagnostics numbers change between refreshes.

## 14. Optional (only after Phases 1–6 pass)
- AES-256-GCM encryption at rest for `accounts.access_token`, `pending_connections.access_token`, and `mastodon_apps.client_secret`, with the key from `.env` (`TOKEN_KEY`, 32 bytes base64).
- GitHub Actions: `node --test` and `flutter test` on Ubuntu.
- Keyword search (`content_text LIKE :q`, parameterised).
- Incremental fetching (Mastodon `since_id`; Instagram `since`).
- UI polish and animations.

## 15. Left to the builder
- Exact colours, spacing, app icon.
- Page sizes within the documented limits.
- Wording of user-facing messages (must stay free of technical internals).

## 16. Sources (official docs, read 2026-11-30)
- Instagram:
  - [Get started](https://developers.facebook.com/docs/instagram-platform/instagram-api-with-instagram-login/get-started)
  - [Business Login](https://developers.facebook.com/docs/instagram-platform/instagram-api-with-instagram-login/business-login)
  - [access_token](https://developers.facebook.com/docs/instagram-platform/reference/access_token)
  - [refresh_access_token](https://developers.facebook.com/docs/instagram-platform/reference/refresh_access_token)
  - [IG User media](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media)
  - [IG Media](https://developers.facebook.com/docs/instagram-platform/reference/instagram-media)
  - [Overview](https://developers.facebook.com/docs/instagram-platform/overview)
- Mastodon:
  - [apps](https://docs.joinmastodon.org/methods/apps/)
  - [oauth](https://docs.joinmastodon.org/methods/oauth/)
  - [scopes](https://docs.joinmastodon.org/api/oauth-scopes/)
  - [tokens](https://docs.joinmastodon.org/api/oauth-tokens/)
  - [timelines](https://docs.joinmastodon.org/methods/timelines/)
  - [Status](https://docs.joinmastodon.org/entities/Status/)
  - [MediaAttachment](https://docs.joinmastodon.org/entities/MediaAttachment/)
  - [rate limits](https://docs.joinmastodon.org/api/rate-limits/)
  - [guidelines](https://docs.joinmastodon.org/api/guidelines/)
  - [HTML sanitisation](https://docs.joinmastodon.org/spec/activitypub/#sanitization)
  - [Error](https://docs.joinmastodon.org/entities/Error/)
- Node and Express:
  - [Node releases](https://nodejs.org/en/about/previous-releases)
  - [Node release schedule](https://github.com/nodejs/Release)
  - [node:sqlite (v24)](https://nodejs.org/docs/latest-v24.x/api/sqlite.html)
  - [Express 5 install](https://expressjs.com/en/5x/starter/installing)
- Cloudflare:
  - [Quick Tunnels](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/do-more-with-tunnels/trycloudflare/)
  - [Tunnel get started](https://developers.cloudflare.com/tunnel/get-started/)
