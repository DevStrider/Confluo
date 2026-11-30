# Real-API verification log

This records what Confluo's code assumes about Instagram, Mastodon and its toolchain, and the **evidence** for each assumption. An item is marked ✅ only after it was observed against the real service. Until then it is ⏳ (pending) and the code treats it as unconfirmed.

How to fill in the pending items: run `npm run probe -- mastodon` and `npm run probe -- instagram` (see `docs/SETUP.md`), then paste the relevant output lines here.

## Toolchain (checked 2026-11-30)

| Item | Evidence | Status |
|---|---|---|
| Node 24 LTS for the backend | `node -v` → `v24.22.3` (Homebrew `node@24`) | ✅ |
| `express` 5.3.0, `dotenv` 18.0.10, `htmlparser2` 12.0.0 are the latest | `npm view <pkg> version` on 2026-11-30 | ✅ |
| `node:sqlite` needs no flag on Node 24.15+ | Node 24 docs: "Stability: 1.2 – Release candidate" (v24.15.0) | ✅ (docs) |
| Xcode builds the iOS app with Swift 6 strict concurrency | `xcodebuild test` → `** TEST SUCCEEDED **` (iPhone 18 Pro simulator) | ✅ |

## Instagram API with Instagram Login

| Question | Assumed in code | Evidence | Status |
|---|---|---|---|
| Graph API version | `v27.0` (`IG_API_VERSION`) | Meta docs: "The latest API version is: v27.0" | ✅ (docs), ⏳ real call |
| Scope for profile + media | `instagram_business_basic` | Meta Business Login docs | ✅ (docs), ⏳ real login |
| Redirect must be https and match exactly | https `PUBLIC_URL` + `/oauth/instagram/callback` | Exact-match documented; https not stated | ⏳ |
| Team account can log in in development mode (app role / tester) | Yes | "Standard Access" for accounts with app roles | ⏳ |
| `children{media_type,media_url,thumbnail_url}` field expansion works on `/me/media` | Yes, with per-album fallback | not documented explicitly | ⏳ probe prints `childrenExpanded` |
| `limit` honoured on `/me/media` | Yes | not documented on the page read | ⏳ probe prints `limitHonoured` |
| Invalid token → HTTP status and `error.code` | 400 + code 190 / `OAuthException` | general Graph API docs only | ⏳ probe prints `instagram invalid token` |
| Rate-limit codes | 4 / 17 / 32 / 613 or HTTP 429 | general Graph API docs only | ⏳ (cannot be triggered safely) |
| Videos with licensed audio omit `media_url` | handled (`url: null`) | documented | ✅ (docs) |

## Mastodon (`mastodon.social`)

| Question | Assumed in code | Evidence | Status |
|---|---|---|---|
| Server supports PKCE S256 and the `profile` scope | yes (4.3+) | probe prints `mastodon server metadata` | ⏳ |
| `POST /api/v1/apps` with `redirect_uris` array + `scopes` | yes | Mastodon docs | ✅ (docs), ⏳ real call |
| Granted scope equals `read:statuses profile` | yes | probe prints `grantedScope` | ⏳ |
| Home timeline `limit=40` returns ≤40 statuses | yes | Mastodon docs (max 40) | ✅ (docs), ⏳ real call |
| Invalid token → 401 `{"error":"The access token is invalid"}` | yes | Mastodon docs | ⏳ probe prints `mastodon invalid token` |
| Rate-limit headers present | `X-RateLimit-*` | probe prints `headers` | ⏳ |

## Results

_No real-API runs yet: blocked on the team setup in `docs/SETUP.md` (Meta app, Mastodon account, stable https URL)._
