# Confluo — Design

**Course:** NETW903 Winter 2026, Project #1 "A (Social) Media Integrator"
**Due:** Wednesday 9 December 2026 (source code + report/presentation + screen-recorded demo)
**Revised:** 6 Dec 2026, after merging Amr's demo app (theme decided, filtering in the app)
**Team:** 4–5 students

## 1. Intent

A mobile app (Flutter) that lets a user log in with their **Twitch** and **Tumblr** accounts and see posts from both
in **one feed ordered by date/time**, with filters, refresh, photos and videos. It exists to be graded, so every
requirement below must be visibly demonstrable in the demo video and explainable in the discussion.

## 2. Requirements (PDF + extra instructions, merged)

| # | Requirement | Source |
|---|-------------|--------|
| R1 | Login with your social accounts (both platforms) | PDF |
| R2 | Combine feeds from both sources in one page, **ordered by date/time** | PDF + extra 1 |
| R3 | Clear visual distinction per platform (colour + platform logo) | extra 1 |
| R4 | Filter posts by **date**, **author**, **account/platform** (done in the app on the posts loaded from the DB) | PDF |
| R5 | Refresh the feed to get updated posts. **Our choice: latest posts (chronological)**, stated in README and report | extra 2 |
| R6 | No API keys / secrets in source code (optional but we do it) | extra 3 |
| R7 | Structured, organised code (not spaghetti) | extra 4 |
| R8 | Photos and videos, not just text | extra 5 |
| R9 | Database stores post ID, platform, content, author, timestamp, media URLs. Refresh must **not** create duplicates | extra 6 |
| R10 | Failed API requests, unavailable posts, no internet: handled without crashing | extra 7 |
| R11 | Every team member can explain the data flow: platform API → backend → DB → app UI | extra 8 |
| R12 | Report: platforms, engines, IDEs, features, demo recording | PDF p.3 |

## 3. Platform choice

- **Twitch** (Helix API). Twitch has no "posts", so a post = a **past broadcast (VOD)** or a **clip** from a channel
  the logged-in user follows. Media = thumbnail + in-app Twitch embed player.
- **Tumblr** (API v2, NPF format). Post = a post on the logged-in user's **dashboard** (blogs they follow).
  Media = images and Tumblr-hosted MP4 videos, both rendered natively.
- **Why not Instagram:** the Basic Display API was shut down Dec 2024. The remaining Instagram API only returns the
  logged-in *professional* account's **own** media, not a feed, and needs a Business/Creator account + Meta app setup.

## 4. Approaches considered

| Approach | Verdict |
|----------|---------|
| **A. Flutter app → own Node.js backend → Twitch/Tumblr APIs, SQLite on the backend** | **Chosen.** Secrets stay on the server (R6), the "backend ↔ DB" story the graders ask for (R9, R11) is real, and dedup is a plain SQL upsert. |
| B. Flutter-only, calling APIs directly, local SQLite (sqflite) | Rejected: client secrets would ship inside the app (fails R6), and there is no backend to explain (R9/R11 wording). |
| C. Firebase (Auth + Firestore + Cloud Functions) | Rejected: Twitch/Tumblr are not built-in Firebase providers, so custom OAuth in Functions is needed anyway. More setup, harder to explain in 4 days. |

## 5. Architecture

```
┌────────────────┐  HTTPS/JSON   ┌───────────────────────────┐   OAuth2 + REST   ┌─────────────┐
│ Flutter app    │ ────────────▶ │ Node.js + Express server  │ ────────────────▶ │ Twitch Helix│
│ (app/ folder)  │ ◀──────────── │  routes → services →      │ ────────────────▶ │ Tumblr v2   │
│ session token  │               │  platform clients/mappers │                   └─────────────┘
│ in secure      │               │        │                  │
│ storage        │               │        ▼                  │
└────────────────┘               │  SQLite (node:sqlite)     │
                                 └───────────────────────────┘
```

- **Secrets**: `server/.env` (git-ignored) holds client IDs/secrets. The app only holds an opaque session token
  (in `flutter_secure_storage`) and the server URL (passed with `--dart-define`).
- **Login (R1)**: app gets an anonymous session from `POST /api/session`, then opens
  `GET /auth/{platform}/start?session=…` in a system browser sheet (`flutter_web_auth_2`). Server runs the
  OAuth2 authorization-code flow, stores the user's access/refresh tokens in `accounts`, and redirects to
  `confluo://auth?platform=…&status=ok|error`.
- **Refresh (R5)**: `POST /api/feed/refresh` → for each linked account: refresh token if expired → fetch latest posts →
  map to one `NormalizedPost` shape → **upsert** on `UNIQUE(platform, platform_post_id)` (R9) → link to user.
  Platforms are fetched independently, so one failing does not block the other (R10).
- **Read (R2)**: `GET /api/feed?limit=300` → SQL `… ORDER BY created_at DESC`. **Filters (R4)** run in the app (`FeedFilter.apply`) on those posts: instant, and they keep working on what is loaded when offline.

### Database (SQLite)

```
users(id PK, created_at)
sessions(token PK, user_id → users, created_at)
accounts(id PK, user_id → users, platform, platform_user_id, username,
         access_token, refresh_token, expires_at, UNIQUE(user_id, platform))
posts(id PK, platform, platform_post_id, kind, author_id, author_name, author_avatar_url,
      title, text, post_url, created_at, first_fetched_at, last_fetched_at,
      UNIQUE(platform, platform_post_id))
media(id PK, post_id → posts ON DELETE CASCADE, position, type, url, thumbnail_url, width, height,
      UNIQUE(post_id, position))
user_posts(user_id → users, post_id → posts, PRIMARY KEY(user_id, post_id))
```

- `INSERT` happens on refresh for posts never seen. `UPDATE` happens on refresh for posts already stored (title/text/
  media may change). `SELECT` happens on every feed load / filter change. A refresh replaces the media rows of posts already stored; posts leave a feed only when an account is unlinked or replaced.

## 6. Error handling (R10)

| Situation | Behaviour |
|-----------|-----------|
| Phone offline / server unreachable | Keep showing the posts already on screen; banner "No connection, showing saved posts"; pull-to-refresh retries |
| One platform API fails (5xx, timeout) | Other platform still saved; app shows "Tumblr couldn't be refreshed: …" banner |
| Access token expired | Server uses refresh token automatically; if that fails → "Twitch login expired, reconnect" with a button |
| Image/video URL dead, post deleted | Placeholder "Media unavailable" + "Open original" button; the card still renders |
| Twitch embed refuses to play | Fall back to opening the VOD/clip URL externally |

## 7. Theme: One Piece × Naruto (decided)

The app started from Amr's demo (`app/`, merged 5 Dec 2026), which already set the look:

- **Palette:** white surfaces and Grand-Line sea blues (`#1E9BD7`, `#0B5FA5`, `#083B6B`) with straw-hat yellow, hat-band red and Naruto orange (`#F7941D`) as accents (`app/lib/core/theme/app_colors.dart`).
- **Original SVG icons** *inspired by* both series (`app/assets/icons/`): ship's wheel (Feed), log pose (Explore), straw hat (Crew), scroll (Settings), kunai (filter), shuriken (loader), leaf swirl, waves, logo. They were drawn for the project, so they can ship; official artwork is not used.
- **Naruto additions (5 Dec):** headband, ramen bowl and chakra-orb icons. Pull-to-refresh with a spinning orange shuriken. After each refresh, a snackbar says *"12 new posts · 3 shadow clones dispelled"*, which shows the no-duplicates rule (R9) in the demo. Naruto-flavoured messages ("Jutsu failed on Tumblr: …", "Chakra connection lost: …", empty feed "Grab some ramen and pull to refresh."). The welcome tagline is *"Every sea, every village. Believe it!"*, with a headband-striped Connect button and an orange active-tab wave.

**Platform colours (Twitch `#9146FF`, Tumblr `#001935`) stay fixed** and are used only for the badge and card stripe, because R3 depends on them. The earlier theme-switcher idea is dropped.

## 8. Non-goals

Posting, liking, commenting; push notifications; web/desktop builds (the `app/web` and `app/windows` folders stay but are not tested); deploying the server publicly (it runs on a
laptop for the demo); Twitch live streams (stretch only); offline storage on the phone beyond what is on screen.

## 9. Constraints

- Node.js ≥ 22.13 (built-in `node:sqlite`, `fetch`, `--env-file`, `node:test`). Machine has Node 26.
- Flutter 3.50 stable, Dart ≥ 3.14. The app lives in **`app/`**; the root template project is removed. **Material widgets are
  imported from `package:material_ui/material_ui.dart`** (Flutter 3.50 split Material out; Amr's demo still uses the
  old import and is migrated in plan Task 9).
- OAuth redirect must reach the laptop server: Twitch only allows `http://localhost` or HTTPS. Demo on the
  **iOS Simulator** (shares the Mac's `localhost`) or expose the server through an ngrok HTTPS URL
  (`PUBLIC_BASE_URL`).

## 10. Left to the builder

Exact widget layout and spacing, copy wording, page sizes, which Twitch channels appear (whatever the demo
account follows), how many followed channels to poll (plan says 20).
