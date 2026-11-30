# Confluo Architecture

This document explains how Confluo works from end to end: what each part does, how the parts talk to each other, and why it was built this way. Every team member should be able to explain everything here. For the full reasoning behind each decision, see the design document (`docs/superpowers/specs/2026-11-30-confluo-design.md`). For the exact JSON of every request and response, see `docs/API.md`.

## 1. The big picture

```
┌── iOS app (SwiftUI) ──────────────┐  HTTPS + "Authorization: Bearer"  ┌── Backend (Node 24 + Express 5) ─┐   HTTPS   ┌─ Instagram Graph API v27.0
│ Pairing · Accounts · Feed ·        │ ────────────────────────────────► │ pairing · sessions · connect ·  │ ────────► │
│ Filters · Post detail · Diagnostics│ ◄──────────────────────────────── │ refresh · feed · diagnostics    │ ◄──────── └─ Mastodon REST API
│ Keychain: session token only       │        JSON (docs/API.md)         │          │ parameterised SQL    │
└────────────────────────────────────┘                                   │          ▼                      │
            ▲  images and videos are downloaded directly                 │   SQLite file (WAL, FKs on)     │
            └────────────────────── from the platforms' CDNs ────────────┘└─────────────────────────────────┘
```

There are three actors:

1. **The iOS app** shows things and sends user actions. It never talks to Instagram or Mastodon APIs, and it never sees their tokens.
2. **The backend** does all the integration work:
   - logs in to the platforms (OAuth)
   - keeps the tokens
   - fetches posts, converts them to one shape, and stores them without duplicates
   - answers the app's questions with SQL queries
3. **The platforms** (Instagram, Mastodon) are external web APIs that return JSON in two different formats.

**Why this split?**
- The course requires a database "connected to your backend".
- Secrets stay on the server.
- Filters become simple SQL.
- There is exactly one data path to explain: **platform → backend → SQLite → backend → app**.

## 2. The four flows

### 2.1 Pairing (proving the phone belongs to the team)

The backend is reachable on the public internet through an https tunnel, so it must reject strangers.

```
Team member (terminal)         App                               Backend                         SQLite
npm run pair ─────────────────────────────────────────────────►  createPairingCode()  ──────────► pairing_codes (hash, +10 min)
   prints 7KQ4-MZ2D
                         user types code ──► POST /api/pair {code} ──► redeemPairingCode():
                                                                        hash matches, unused, unexpired? ─► mark used
                                                                        new random token (256 bit) ───────► sessions (hash, +30 days)
                         ◄── 201 {session_token, expires_at} ──
                         stores token in Keychain
```

- The **code is single-use and lives 10 minutes**.
- Pairing is **rate-limited**: 5 attempts per 15 minutes per IP, so the 8-character code can't be brute-forced.
- The database stores **only SHA-256 hashes** of codes and tokens. A stolen database file can't be used to log in.
- Every later request carries `Authorization: Bearer <token>`. `requireSession` hashes the token and looks it up.
  - Unknown, expired or revoked sessions get `401 unauthenticated`.
  - `npm run sessions -- revoke <id>` logs a phone out.

### 2.2 Connecting Instagram or Mastodon (OAuth)

```
App                               Backend                                         Platform
POST /api/connect/mastodon/start ─► new random state (+10 min, bound to session),
                                    PKCE verifier (Mastodon) ─► oauth_states
◄── { authorize_url } ────────────
opens login sheet (ASWebAuthenticationSession) ──────────────────────────────────► user logs in, approves
                                  ◄── GET /oauth/mastodon/callback?code&state ──────
                                  state valid & unused? mark used
                                  exchange code (+ client secret, + PKCE) ───────► token
                                  fetch profile ─────────────────────────────────► who is this?
                                  store pending_connections (handoff hash, +2 min)
◄── 302 confluo://connect/done?handoff=<one-time code> (login sheet closes)
POST /api/connect/complete {handoff} ─► same session? unused? unexpired?
                                         → becomes the account (or replaces a different one)
◄── { account, replaced_previous } ─
```

Key points to be able to explain:
- **The platform token never leaves the server.** The `confluo://` URL carries only a handoff code. The code is useless by itself: it works once, for 2 minutes, and only together with the session that started the login, sent in a POST body over HTTPS.
- **`state`** stops a forged callback (CSRF). It is random, expires, is single-use, and is tied to one session.
- **PKCE** (Mastodon): the server sends `code_challenge = SHA-256(verifier)` and later proves it knows `verifier`, so an intercepted code is worthless.
- **Instagram** gives a 1-hour token, which we immediately exchange for a 60-day one. That one is refreshed during a sync once it is at least 24 hours old and has fewer than 7 days left.
- **Single-use codes are never retried.** If the code exchange fails, we report `error=failed` rather than send the code twice.
- **Reconnecting** the same account updates the token and keeps the posts. Connecting a *different* account on the same platform deletes the old account, and the foreign keys cascade to its posts and media.

### 2.3 Refresh (fetching and storing posts)

`POST /api/refresh` → `services/refresh.js`:

1. **Single-flight and cooldown.**
   - If a refresh is already running, the new request waits for it and gets the same answer.
   - Within 30 s of the last refresh, the server answers `429 refresh_cooldown`, and the app shows "Up to date".
2. **Snapshot** the connected accounts (`id`, `platform_user_id`).
3. **Fetch both platforms at the same time** (`Promise.all`), all within one **45-second deadline**.
   - Instagram: `GET graph.instagram.com/v27.0/me/media` (the account's own latest posts, with carousel children).
   - Mastodon: `GET /api/v1/timelines/home?limit=40` (the latest posts from accounts it follows).
   - Each request has a 10 s timeout and is measured: status, latency, bytes, attempts.
   - Only idempotent GETs get one retry.
4. **Normalise** both formats into one `NormalizedPost` shape (`platforms/instagram.js`, `platforms/mastodon.js`):
   - Mastodon HTML becomes plain text (`platforms/html.js`).
   - Boosts store the original post plus "boosted by".
   - Content warnings and the sensitive flag are kept.
   - Only `http(s)` URLs survive (`platforms/safe-url.js`).
5. **Commit one platform at a time, each in its own transaction** (`BEGIN IMMEDIATE … COMMIT`):
   - **Re-check** that the account still exists with the same user. If it was disconnected or replaced during the fetch, the posts are discarded (`account_changed`).
   - **Upsert** each post: `INSERT … ON CONFLICT (account_id, platform_post_id) DO UPDATE`. The `UNIQUE` constraint makes duplicates impossible, so refreshing twice changes nothing but `last_fetched_at`.
   - Replace the post's media rows, because Instagram CDN links expire.
   - Set `accounts.last_synced_at`.
   - Any error rolls back **that platform only**. The other platform's posts are still saved.
6. **Record** one `sync_runs` row per platform, whether it succeeded or failed. This is what Diagnostics shows.
7. Return per-platform results: `inserted`, `updated`, `outcome`, `error`.

**Latest, not popular:** both platforms are queried for their *reverse-chronological* (latest) posts. We state this in the report as the brief requires.

### 2.4 Reading the feed

`GET /api/feed?from&to&tz&platforms&authors&limit&cursor` → `services/feed.js`. It is one parameterised SQL query:

```sql
SELECT p.* FROM posts p JOIN accounts a ON a.id = p.account_id      -- only connected accounts
WHERE (:from IS NULL OR p.created_at >= :from)                       -- date filter (start of day in tz, as UTC)
  AND (:to_exclusive IS NULL OR p.created_at < :to_exclusive)        -- end date is inclusive → < next day
  AND (:platforms IS NULL OR p.platform IN (SELECT value FROM json_each(:platforms)))
  AND (:authors IS NULL OR (p.platform || ':' || p.author_id) IN (SELECT value FROM json_each(:authors)))
  AND (:c_created IS NULL OR p.created_at < :c_created OR (p.created_at = :c_created AND p.id < :c_id))
ORDER BY p.created_at DESC, p.id DESC
LIMIT :limit_plus_one;
```

- **Why `json_each`?** Lists (platforms, authors) are bound as one JSON parameter, so no SQL is ever built from strings, and SQL injection is impossible.
- **Why a `(created_at, id)` cursor?** Paging by `created_at` alone would skip or repeat posts that share a timestamp. Offset paging would shift when new posts arrive. The cursor names the exact last row seen.
- **Time zones:** "Today" in Cairo is not "today" in UTC. The app sends its IANA time zone, and the server converts local midnight to a UTC instant (`zonedDayStartUtc`).
- Fetching `limit + 1` rows tells us whether there is a next page. Media for the page is loaded in a second query.

## 3. The database

One SQLite file (`server/data/confluo.db`, git-ignored), opened by `db/db.js` with Node's built-in `node:sqlite`.

| Setting | Why |
|---|---|
| `journal_mode = WAL` | Readers (feed) don't block the writer (refresh) |
| `foreign_keys = ON` | `ON DELETE CASCADE` really removes a disconnected account's posts and media |
| `busy_timeout = 5000` | Wait up to 5 s for a lock instead of failing |
| `BEGIN IMMEDIATE` transactions | Take the write lock at the start, so the "is the account unchanged?" check and the inserts can't be interleaved with a disconnect |

| Table | Holds | Written when | Read when | Deleted when |
|---|---|---|---|---|
| `pairing_codes` | hash of each one-time code | `npm run pair` | `POST /api/pair` | expired/used (hourly cleanup) |
| `sessions` | hash of each device token, expiry, revoked flag | pairing | every `/api` request | never (revoked/expired rows stay for audit) |
| `oauth_states` | OAuth `state`, PKCE verifier, owning session | connect start | callback (then marked used) | cleanup |
| `pending_connections` | result of a callback, waiting to be claimed | callback | connect complete | cleanup |
| `mastodon_apps` | Confluo's client id/secret per instance + redirect URL | first Mastodon connect | each Mastodon connect/disconnect | never |
| `accounts` | the one Instagram and one Mastodon account + token | connect complete, refresh (status, last sync, refreshed token) | refresh, feed join, accounts screen | disconnect / replaced by another account |
| `posts` | one row per post, unique per (account, platform post id) | refresh (upsert) | feed, authors, diagnostics totals | cascade from accounts |
| `media` | photos/videos/gifs of a post, in carousel order | refresh (replaced each time) | feed | cascade from posts |
| `sync_runs` | measurements of every platform fetch | refresh | diagnostics | after 7 days |

All timestamps are ISO 8601 UTC strings (`2026-12-03T10:15:02.120Z`), which sort correctly as text.

## 4. Errors and reliability

- **One error shape** for the app: `{ "error": { "code", "message" } }`. Messages are fixed and safe to show; details go only to the redacted server log.
- **Platform failures never crash anything, and never cancel the other platform:**

| What happened | Code | What the user sees |
|---|---|---|
| No answer in 10 s / 45 s budget | `timeout` | Banner: try again later |
| DNS/TLS/connection failure | `network` | Banner |
| Token invalid or expired | `auth_expired` | Banner + "Reconnect" on Accounts (`status = reauth_required`) |
| Rate limit | `rate_limited` | Banner |
| Mastodon 206 "feed regenerating" | `partial` | Posts saved, info note |
| Platform 5xx | `upstream_error` | Banner (after one retry for reads) |
| Unreadable response / bad value | `invalid_payload` | Banner; that platform's batch rolled back |
| Account changed mid-refresh | `account_changed` | Nothing; posts discarded |

- **Retries are operation-aware.** `httpRequest` retries only when the caller asks. Only idempotent GETs ask. Code exchanges, token exchanges, app registration and revocation are never retried.
- **Response size cap:** platform responses over 5 MB are rejected.

## 5. Security summary

See `docs/SECURITY.md` for the checklist with evidence. In short:
- Device pairing with single-use codes, plus 30-day revocable sessions.
- Only hashes of codes and tokens are stored.
- Tokens never appear in URLs.
- OAuth uses `state` + PKCE, and the result comes back as a session-bound single-use handoff.
- Every SQL statement is parameterised (a test fails the build otherwise).
- The logger redacts secrets: sensitive keys, `key=value` pairs, bearer tokens, URL query strings.
- `.env`, the database and `Config.xcconfig` are git-ignored, and a test fails if any is committed.
- Only `http(s)` URLs from platform data reach the app.

## 6. The iOS app

The app is a thin client of `docs/API.md`:
- `APIClient` is an `actor` that wraps `URLSession`. Requests time out after 15 s, except refresh (60 s).
- The session token lives only in the Keychain.
- Every screen model is `@MainActor @Observable`, so UI state is changed only on the main thread.
- The feed model ignores responses that arrive after the filters changed, so an old answer can never overwrite a newer one.
- The Diagnostics screen shows the server's recorded measurements (`GET /api/diagnostics`) and the app's own `URLSessionTaskMetrics`: DNS, connect, TLS, time to first byte, bytes, protocol. A missing value is shown as "—", never 0.

## 7. File map (backend)

| File | Purpose |
|---|---|
| `src/index.js` | Builds the Express app from its dependencies; `main()` starts it |
| `src/config.js` | Reads and validates `.env`; refuses to start on missing or non-https values |
| `src/errors.js` | `ApiError` and the safe JSON error handler |
| `src/logging.js` | JSON logger that redacts secrets |
| `src/db/schema.sql`, `src/db/db.js` | Tables; opening, pragmas, migrations, `transaction()`, cleanup |
| `src/security/tokens.js` | Random tokens, SHA-256, PKCE, pairing-code format |
| `src/security/pairing.js` | Create/redeem pairing codes; pairing rate limit |
| `src/security/sessions.js` | `requireSession` middleware; revoke/list sessions |
| `src/security/secret-scan.js` | Finds credential-shaped strings (used by tests) |
| `src/auth/instagram-oauth.js` | Instagram login URLs, token exchanges, refresh, profile |
| `src/auth/mastodon-oauth.js` | Mastodon app registration, PKCE login, profile, revoke |
| `src/auth/connect.js` | The connect flow: start, callback, complete, accounts, disconnect |
| `src/platforms/http.js` | The one HTTP client: timeouts, deadline, opt-in retries, measurements, size cap |
| `src/platforms/errors.js` | Error codes for platform failures |
| `src/platforms/instagram-errors.js` | Maps Instagram error responses to those codes |
| `src/platforms/instagram.js`, `mastodon.js` | Fetch latest posts and normalise them into one shape |
| `src/platforms/html.js` | Mastodon HTML → plain text |
| `src/platforms/safe-url.js` | Keeps only http(s) URLs |
| `src/services/refresh.js` | The refresh flow (§2.3) |
| `src/services/feed.js` | Feed and authors queries (§2.4) |
| `src/services/diagnostics.js` | Builds the diagnostics response from `sync_runs` |
| `src/routes/api.js` | `/api` router: pairing, then session check, then feature routes |
| `src/routes/feed-routes.js` | Validates feed query parameters; feed/authors/diagnostics routes |
| `scripts/pair.js`, `scripts/sessions.js` | CLI for pairing codes and sessions |
| `scripts/probe.js`, `scripts/anonymize-fixture.js` | Real-API check and fixture anonymiser |
