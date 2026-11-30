# Security checklist

Security was an optional part of the brief. This file lists each protection Confluo has and the **evidence** for it: an automated test or a manual check. ✅ means verified; ⏳ means pending a real-API run.

| # | Protection | Evidence | Status |
|---|---|---|---|
| 1 | No API keys or tokens in source code or the app | Secrets only in `server/.env` (git-ignored). The app holds only `API_BASE_URL`. Test `no secrets tracked` (`hygiene.test.js`) fails if `.env`, `*.db` or `Config.xcconfig` is committed | ✅ |
| 2 | Committed fixtures and docs contain no credentials | `secret-scan.test.js`, `committed fixtures and docs contain no secrets` | ✅ |
| 3 | Only paired devices can use the API | `auth-session.test.js`; `security.test.js` `all /api routes except /api/pair require auth` | ✅ |
| 4 | Pairing codes are single-use, expire in 10 min, and brute force is limited | `pairing code is single-use`, `…expires after 10 minutes`, `6th pair attempt within 15 min → 429` | ✅ |
| 5 | Sessions expire (30 days) and can be revoked | `expired session…`, `revoked session → 401`, `logout revokes current session`; CLI `npm run sessions -- revoke <id>` checked manually on a temp DB | ✅ |
| 6 | Only hashes of codes, session tokens and handoff codes are stored | `pair with valid code returns token and stores only its hash` (scans the DB and WAL files for the token) | ✅ |
| 7 | Session and platform tokens never appear in URLs | `security.test.js`: `no route ever puts a session token or platform token in Location or logs`; `callback success → handoff only…` | ✅ |
| 8 | OAuth `state` is random, single-use, 10-min, session-bound; PKCE S256 for Mastodon | `connect.test.js` (expired/reused/wrong-platform state; PKCE verifier passed) | ✅ |
| 9 | Handoff code: single-use, 2 min, only for the session that started the login | `complete with the wrong session, twice, or late → 400 invalid_handoff` | ✅ |
| 10 | Single-use OAuth codes are never retried | `exchangeCode is never retried` (both platforms) | ✅ |
| 11 | All SQL is parameterised | `no template literal inside prepare(` (`hygiene.test.js`); SQL-injection filter tests in `feed.test.js` | ✅ |
| 12 | Logs never contain secrets | `logging.test.js` (keys, `key=value`, bearer tokens, URL queries, long keys, whitespace tricks; linear-time on hostile input) | ✅ |
| 13 | Error responses expose no internals | `thrown Error becomes 500 without stack`; `error responses never include stack traces or upstream bodies` | ✅ |
| 14 | Untrusted platform URLs can't be `javascript:`/`file:` | `safe-url.test.js` | ✅ |
| 15 | Oversized platform responses are rejected (5 MB) | `responses over maxBytes are rejected…` | ✅ |
| 16 | Transport is HTTPS only | `config.js` refuses a non-https `PUBLIC_URL`/`MASTODON_INSTANCE`; iOS `AppConfig` rejects non-https; no App Transport Security exceptions | ✅ |
| 17 | Disconnecting revokes the Mastodon token | `DELETE /api/accounts/mastodon calls revokeToken…` | ✅ (stub), ⏳ real |
| 18 | Real backend log during a demo run contains no tokens | manual check during Phase 7 rehearsal | ⏳ |

## Known limitations (documented, accepted for a course project)

- **Tokens at rest:** platform tokens are stored unencrypted in the SQLite file on the team laptop. Encrypting them (AES-256-GCM, spec §14) is an optional extra.
- **Instagram development mode:** only accounts with a role on the Meta app can log in.
- **The pairing rate limit is in memory,** so it resets when the server restarts.
