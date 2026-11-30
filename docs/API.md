# Confluo Backend API

**Status: Draft v0.1** (Phase 1). It will be finalised as v1.0 in Task 13, after the real Instagram/Mastodon checks in Phase 2. Changes from v0.1 will be listed in the changelog at the end.

The iOS app talks **only** to this API. Instagram and Mastodon are never called from the phone, except to download images and videos from the URLs returned here.

The examples below are checked by `server/test/contract.test.js`. Every example marked `<!-- example: Kind -->` must match the contract schema in `server/test/support/contract.js`, so if you change one, change the other.

## Conventions

- **Transport:** HTTPS only, via the backend's public URL (`PUBLIC_URL`). JSON bodies are UTF-8, with `Content-Type: application/json`. Request bodies are limited to 100 kB.
- **Times:** ISO 8601 UTC strings with milliseconds, e.g. `2026-12-03T10:15:02.120Z`.
- **IDs:** always strings.
- **Nullable fields:** they are always present, with `null` when there is no value. Keys are never omitted.
- **Authentication:** `Authorization: Bearer <session_token>` on every `/api/*` route except `POST /api/pair`.
  - Missing, expired (30 days) or revoked sessions get `401 unauthenticated`. The app then deletes its token and shows Pairing.
  - **Tokens never appear in URLs.**
- **Client timeouts:** the app waits **60 s** for `POST /api/refresh` (the server finishes within its 45 s budget) and **15 s** for everything else.

### Errors

Every error uses the same shape. `message` is safe to show to the user. Extra fields appear only where noted (e.g. `retry_after_s`).

<!-- example: Error -->
```json
{ "error": { "code": "unauthenticated", "message": "Please pair this device again." } }
```

| HTTP | `code` | When |
|---|---|---|
| 400 | `invalid_json` | Body is not valid JSON |
| 400 | `invalid_code` | Pairing code wrong, used or expired |
| 400 | `invalid_handoff` | Handoff code wrong, used, expired, or started by another device |
| 400 | `invalid_filter` | Bad feed query parameter or cursor |
| 401 | `unauthenticated` | Missing/expired/revoked session |
| 404 | `not_found` | Unknown route |
| 404 | `unknown_platform` | Platform is not `instagram` or `mastodon` |
| 404 | `not_connected` | Disconnecting a platform that isn't connected |
| 413 | `payload_too_large` | Body over 100 kB |
| 429 | `too_many_attempts` | More than 5 pairing attempts in 15 min from one IP |
| 429 | `refresh_cooldown` | Refresh within 30 s of the previous one. Includes `retry_after_s` (integer) |
| 500 | `internal` | Unexpected server error (details only in the server log) |

## Platform outcome and error codes (used in refresh and diagnostics)

`outcome` is one of `success`, `partial`, `error`, `skipped`. An `error` object (shape `{ code, message }`) has one of these `code` values:

| `code` | Meaning | App behaviour |
|---|---|---|
| `timeout` | Platform didn't answer in time (10 s per request, 45 s overall) | Banner: try again later |
| `network` | DNS/TLS/connection failure to the platform | Banner: try again later |
| `auth_expired` | Platform login expired or revoked | Banner + "Reconnect" on Accounts |
| `rate_limited` | Platform rate limit hit | Banner: try again later |
| `partial` | Mastodon returned 206 (feed regenerating); some posts stored | Info only |
| `upstream_error` | Platform 5xx | Banner: try again later |
| `invalid_payload` | Platform response not understood | Banner |
| `account_changed` | Account disconnected or replaced during the refresh; results discarded | None (silent) |

---

## Routes

### `GET /health`
No auth. Used for liveness checks.

<!-- example: Health -->
```json
{ "status": "ok", "version": "1.0.0" }
```

### `POST /api/pair`
No auth. Exchanges a one-time pairing code (from `npm run pair` on the backend) for a session. The code is case-insensitive, and dashes and spaces are ignored.

<!-- example: PairRequest -->
```json
{ "code": "7KQ4-MZ2D", "device_name": "Ali's iPhone" }
```

`201`:

<!-- example: PairResponse -->
```json
{ "session_token": "hQ3n2Vx8pL0aYb7RkT5uW1cE9sJ4mZ6dF2gH8iK0oPq", "expires_at": "2026-12-31T10:00:00.000Z" }
```

Errors: `400 invalid_code`, `429 too_many_attempts`.

### `POST /api/session/logout`
Revokes the caller's session. Response: `204`, no body.

### `GET /api/accounts`
Lists the connected accounts (0–2 items). Tokens are never included.

<!-- example: AccountsResponse -->
```json
{
  "accounts": [
    { "platform": "instagram", "handle": "confluo_demo", "display_name": "Confluo", "avatar_url": "https://media.example.invalid/avatar/1.jpg",
      "status": "ok", "last_synced_at": "2026-12-03T10:15:02.120Z", "token_expires_at": "2027-01-31T09:00:00.000Z" },
    { "platform": "mastodon", "handle": "@confluo@mastodon.social", "display_name": "Confluo Team", "avatar_url": "https://media.example.invalid/avatar/2.png",
      "status": "reauth_required", "last_synced_at": null, "token_expires_at": null }
  ]
}
```

- `status` is `ok` or `reauth_required`.
- `token_expires_at` is `null` for Mastodon, whose tokens don't expire.

### `POST /api/connect/{platform}/start`
`{platform}` is `instagram` or `mastodon`. The server creates a 10-minute OAuth `state` bound to the caller's session, and returns the platform's login URL. The app opens it with `ASWebAuthenticationSession` (callback scheme `confluo`).

<!-- example: ConnectStartResponse -->
```json
{ "authorize_url": "https://mastodon.social/oauth/authorize?response_type=code&client_id=example&redirect_uri=https%3A%2F%2Fconfluo.example.invalid%2Foauth%2Fmastodon%2Fcallback&scope=read%3Astatuses+profile&state=example&code_challenge=example&code_challenge_method=S256" }
```

Errors: `404 unknown_platform`.

### `GET /oauth/{platform}/callback`
Called by the **platform** (in the login sheet), not by the app directly. It ends with a redirect that closes the login sheet:

- Success: `302 confluo://connect/done?handoff=<one-time code>`
- Failure: `302 confluo://connect/done?error=cancelled|expired|failed`

The handoff code is single-use and expires in 2 minutes. It only works with the session that started the login. It contains no token.

### `POST /api/connect/complete`
Redeems the handoff code from the callback. On success, the account becomes the connected account for that platform.

<!-- example: ConnectCompleteRequest -->
```json
{ "handoff": "Zx81kP0qLm2Nb7Vc4Rt6Yh3Ju9Wg5Ea1Sd8Fo2Ki7U" }
```

`200`:

<!-- example: ConnectCompleteResponse -->
```json
{
  "account": { "platform": "mastodon", "handle": "@confluo@mastodon.social", "display_name": "Confluo Team",
               "avatar_url": "https://media.example.invalid/avatar/2.png", "status": "ok", "last_synced_at": null, "token_expires_at": null },
  "replaced_previous": false
}
```

- `replaced_previous: true` means a **different** account was connected before on that platform. Its posts have been deleted.

Errors: `400 invalid_handoff`.

### `DELETE /api/accounts/{platform}`
Disconnects the account and deletes its posts and media. For Mastodon, the token is also revoked with the platform (best effort).

Response: `204`. Errors: `404 not_connected`, `404 unknown_platform`.

### `POST /api/refresh`
Fetches the **latest** posts (reverse-chronological, not "most popular") from every connected platform and stores them without duplicates.

- Two refreshes at the same time share one run.
- Within 30 s of the previous refresh, the server answers `429 refresh_cooldown` with `retry_after_s`. The app shows "Up to date".
- A failure on one platform never discards the other's results. The response is `200` with a per-platform outcome.
- Server time budget: 45 s. Client timeout: 60 s.

<!-- example: RefreshResult -->
```json
{
  "started_at": "2026-12-03T10:15:01.700Z",
  "finished_at": "2026-12-03T10:15:02.120Z",
  "platforms": [
    { "platform": "instagram", "outcome": "success", "fetched": 25, "inserted": 3, "updated": 22, "skipped": 0,
      "attempts": 1, "http_status": 200, "latency_ms": 412, "response_bytes": 18234, "error": null },
    { "platform": "mastodon", "outcome": "error", "fetched": 0, "inserted": 0, "updated": 0, "skipped": 0,
      "attempts": 1, "http_status": 401, "latency_ms": 96, "response_bytes": 54,
      "error": { "code": "auth_expired", "message": "Mastodon login expired. Reconnect the account." } }
  ]
}
```

- `attempts` counts upstream requests including retries.
- `http_status` and `response_bytes` are `null` when no response arrived (timeout or network error). `latency_ms` is `null` if it wasn't measured.

`429` example: `{ "error": { "code": "refresh_cooldown", "message": "Already up to date.", "retry_after_s": 12 } }`

### `GET /api/feed`
Returns stored posts from the **currently connected** accounts, newest first, with filters and cursor paging.

| Query param | Format | Meaning |
|---|---|---|
| `from` | `YYYY-MM-DD` | First day included (in `tz`) |
| `to` | `YYYY-MM-DD` | Last day included (in `tz`) |
| `tz` | IANA zone, e.g. `Africa/Cairo` | Zone for `from`/`to`. Default `UTC` |
| `platforms` | CSV of `instagram,mastodon` | Only these platforms. Omit for all |
| `authors` | CSV of `platform:author_id` | Only these authors. Omit for all |
| `limit` | 1–100 | Page size. Default 30 |
| `cursor` | opaque string | The `next_cursor` from the previous page |

- Filters combine with AND.
- The cursor encodes the last post's `(created_at, id)`, so posts with equal timestamps are never skipped or repeated.
- `next_cursor` is `null` on the last page.

<!-- example: FeedPage -->
```json
{
  "posts": [
    {
      "id": "1842", "platform": "instagram", "platform_post_id": "17900000000000001",
      "author": { "id": "17840000000000001", "handle": "confluo_demo", "name": "Confluo", "avatar_url": "https://media.example.invalid/avatar/1.jpg" },
      "text": "Sunset at the GUC", "content_warning": null, "sensitive": false, "boosted_by": null,
      "permalink": "https://www.instagram.com/p/EXAMPLE/", "created_at": "2026-12-02T18:04:11.000Z", "edited_at": null,
      "media": [
        { "type": "image", "url": "https://media.example.invalid/image/1.jpg", "preview_url": null, "alt_text": null },
        { "type": "video", "url": null, "preview_url": "https://media.example.invalid/thumb/2.jpg", "alt_text": null }
      ]
    },
    {
      "id": "1841", "platform": "mastodon", "platform_post_id": "113000000000000001",
      "author": { "id": "109000000000000001", "handle": "@user_1@mastodon.social", "name": "User 1", "avatar_url": "https://media.example.invalid/avatar/3.png" },
      "text": "Spoilers for the finale below", "content_warning": "TV spoilers", "sensitive": true, "boosted_by": "@confluo@mastodon.social",
      "permalink": "https://mastodon.social/@user_1/113000000000000001", "created_at": "2026-12-02T17:59:00.000Z", "edited_at": "2026-12-02T18:01:30.000Z",
      "media": [ { "type": "gif", "url": "https://media.example.invalid/gif/4.mp4", "preview_url": "https://media.example.invalid/thumb/4.png", "alt_text": "A cat waving" } ]
    }
  ],
  "next_cursor": "eyJjIjoiMjAyNi0xMi0wMlQxNzo1OTowMC4wMDBaIiwiaSI6MTg0MX0"
}
```

- `media[].type` is `image`, `video` or `gif` (gif = silent looping MP4).
- `url: null` means the file is unavailable (Instagram omits it for videos with licensed music; Mastodon while processing). The app shows `preview_url` and an "Open in Instagram/Mastodon" button.
- When `content_warning` is set, the app collapses `text` behind the warning. When `sensitive` is true, media is blurred until tapped.
- `boosted_by` is set when the post appeared in the feed because someone boosted it (Mastodon).

Errors: `400 invalid_filter`.

### `GET /api/authors`
Lists the authors of stored posts, for the filter picker.

<!-- example: AuthorsResponse -->
```json
{
  "authors": [
    { "platform": "mastodon", "author_id": "109000000000000001", "handle": "@user_1@mastodon.social", "name": "User 1",
      "avatar_url": "https://media.example.invalid/avatar/3.png", "post_count": 12 },
    { "platform": "instagram", "author_id": "17840000000000001", "handle": "confluo_demo", "name": "Confluo",
      "avatar_url": null, "post_count": 9 }
  ]
}
```

### `GET /api/diagnostics`
Real measurements recorded by the server during refreshes, plus database facts. Nothing here is hard-coded.

<!-- example: Diagnostics -->
```json
{
  "server_time": "2026-12-03T10:16:00.000Z",
  "db": { "total_posts": 312, "posts_by_platform": { "instagram": 41, "mastodon": 271 }, "journal_mode": "wal", "foreign_keys": true },
  "platforms": [
    { "platform": "instagram", "connected": true, "status": "ok", "last_synced_at": "2026-12-03T10:15:02.120Z",
      "recent_runs": [
        { "started_at": "2026-12-03T10:15:01.700Z", "endpoint": "GET graph.instagram.com/v27.0/me/media", "outcome": "success",
          "attempts": 1, "http_status": 200, "latency_ms": 412, "response_bytes": 18234,
          "fetched": 25, "inserted": 3, "updated": 22, "skipped": 0, "error": null },
        { "started_at": "2026-12-03T09:40:12.000Z", "endpoint": "GET graph.instagram.com/v27.0/me/media", "outcome": "error",
          "attempts": 2, "http_status": null, "latency_ms": 21003, "response_bytes": null,
          "fetched": 0, "inserted": 0, "updated": 0, "skipped": 0,
          "error": { "code": "timeout", "message": "Instagram did not respond in time." } }
      ] },
    { "platform": "mastodon", "connected": false, "status": null, "last_synced_at": null, "recent_runs": [] }
  ]
}
```

- `recent_runs` holds the last 5 runs per platform, newest first.
- `endpoint` is method + host + path and never includes a query string.
- Any measured value can be `null`, meaning not measured or no response. The app shows "—" for these, never 0.

## Changelog

- **v0.1 (2026-11-30):** first draft, from spec revision 4.
