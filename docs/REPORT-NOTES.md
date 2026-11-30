# Notes for the report and presentation

## Platforms chosen, and why
- **Instagram** (Meta), via the *Instagram API with Instagram Login*. It is free and has a real "Log in with Instagram". Posts include photos, carousels and videos. Limitation: the API returns **only the logged-in account's own posts**; Meta offers no API for the home feed.
- **Mastodon** (`mastodon.social`). It is free, uses standard OAuth 2.0 with no approval process, and returns the **home timeline** of accounts the user follows (many authors). Posts include photos, videos and GIFs.
- **X** was considered and rejected: since February 2026 it charges per post read. **Reddit** was rejected because new API access needs manual approval.

## Refresh: latest, not popular
Both platforms are queried for their **latest posts, newest first** (reverse-chronological), not "most popular". Refresh is pull-to-refresh in the app (`POST /api/refresh`). A second refresh within 30 seconds answers "Up to date" (cooldown). Refreshing again later inserts **0 duplicates**, because the database has a unique key on (account, post id).

## Platforms, engines, IDEs and tools
| Tool | Used for |
|---|---|
| Xcode 27, Swift 6, SwiftUI, AVKit, AuthenticationServices | iOS app |
| XcodeGen | Generates the Xcode project from `project.yml` (no merge conflicts) |
| Node.js 24 LTS, Express 5.3 | Backend web server |
| SQLite via `node:sqlite` | Database (built into Node; no ORM) |
| htmlparser2 | Mastodon HTML → text |
| ngrok (or Cloudflare Tunnel) | Public HTTPS URL for OAuth redirects |
| `node:test`, XCTest | Automated tests |
| Git | Version control |

## Feature list
- Log in with Instagram and Mastodon (OAuth; tokens stay on the server)
- One merged feed ordered by date/time, with platform colours and logos
- Photos, carousels, videos and GIFs, with placeholders for unavailable media
- Content warnings and sensitive-media blur (Mastodon)
- Filters: date range (Today, Last 7 days, custom; in your time zone), authors, accounts/platforms
- Pull to refresh with cooldown; infinite scroll
- Database storage without duplicates (SQLite, transactional)
- Error handling: offline, timeouts, expired logins, rate limits, partial responses, missing media
- Network Diagnostics: real latency, status codes, bytes, attempts, DNS/TLS/connect timings, inserted/updated counts, last sync
- Security: device pairing, expiring/revocable sessions, no secrets in URLs, logs or git

## Known limitations
- Instagram shows only the team account's own posts (an API limit, not a bug).
- Instagram development mode: only accounts with a role on the Meta app can log in.
- iOS only (native SwiftUI).
