# Confluo — Design

**Course:** NETW903 Winter 2026, Project #1 "A (Social) Media Integrator"
**Due:** Wednesday 9 December 2026 (source code + report/presentation + screen-recorded demo)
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
| R4 | Filter posts by **date**, **author**, **account/platform** | PDF |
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
| **A. Flutter app → own Node.js backend → Twitch/Tumblr APIs, SQLite on the backend** | **Chosen.** Secrets stay on the server (R6), the "backend ↔ DB" story the graders ask for (R9, R11) is real, and dedup/filters are plain SQL. |
| B. Flutter-only, calling APIs directly, local SQLite (sqflite) | Rejected: client secrets would ship inside the app (fails R6), and there is no backend to explain (R9/R11 wording). |
| C. Firebase (Auth + Firestore + Cloud Functions) | Rejected: Twitch/Tumblr are not built-in Firebase providers, so custom OAuth in Functions is needed anyway. More setup, harder to explain in 4 days. |

## 5. Architecture

```
┌────────────────┐  HTTPS/JSON   ┌───────────────────────────┐   OAuth2 + REST   ┌─────────────┐
│ Flutter app    │ ────────────▶ │ Node.js + Express server  │ ────────────────▶ │ Twitch Helix│
│ (iOS/Android)  │ ◀──────────── │  routes → services →      │ ────────────────▶ │ Tumblr v2   │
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
- **Read (R2, R4)**: `GET /api/feed?platform=&author=&from=&to=&before=&limit=` → SQL `WHERE … ORDER BY created_at DESC`.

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
  media may change). `SELECT` happens on every feed load / filter change. Nothing is deleted except on account unlink.

## 6. Error handling (R10)

| Situation | Behaviour |
|-----------|-----------|
| Phone offline / server unreachable | Keep showing the posts already on screen; banner "No connection, showing saved posts"; pull-to-refresh retries |
| One platform API fails (5xx, timeout) | Other platform still saved; app shows "Tumblr couldn't be refreshed: …" banner |
| Access token expired | Server uses refresh token automatically; if that fails → "Twitch login expired, reconnect" with a button |
| Image/video URL dead, post deleted | Placeholder "Media unavailable" + "Open original" button; the card still renders |
| Twitch embed refuses to play | Fall back to opening the VOD/clip URL externally |

## 7. Theme: One Piece × Naruto (decision pending)

The team wants One Piece and Naruto in the theme but hasn't picked a direction. The code keeps **all** theme values
in `lib/theme/` so the choice only changes values in one place. **Platform colours (Twitch purple, Tumblr navy) and
logos stay fixed regardless of theme**, because R3 depends on them.

| Option | Idea | Trade-off |
|--------|------|-----------|
| **A. Theme switcher (recommended)** | Toggle in the app bar between **"Grand Line"** (One Piece: ocean navy, straw-hat yellow, red, parchment-cream cards, "wanted poster" card border, *Pirata One* headings) and **"Hidden Leaf"** (Naruto: orange, black, leaf green, scroll-beige cards, *Bangers* headings). | Both anime get equal weight; the switcher is a visible extra feature in the demo; costs one more small widget. |
| B. Anime per platform | Twitch cards styled Naruto, Tumblr cards styled One Piece | Very visible, but fights R3 (Twitch's brand is purple, not orange) and muddles "which platform is this?". |
| C. Single blended theme | One palette mixing both (e.g. orange + navy), anime flavour only in copy and empty states | Least work, least character. |

Flavour copy for either option (empty state, loading, errors), e.g. empty feed "No posts yet, set sail! Pull to
refresh." / "Believe it! Pull to refresh." Images: only artwork the team supplies goes in `assets/theme/`. The
platform logos come from `font_awesome_flutter` brand icons, so no logo image files are needed.

## 8. Non-goals

Posting, liking, commenting; push notifications; web/desktop builds; deploying the server publicly (it runs on a
laptop for the demo); Twitch live streams (stretch only); offline storage on the phone beyond what is on screen.

## 9. Constraints

- Node.js ≥ 22.13 (built-in `node:sqlite`, `fetch`, `--env-file`, `node:test`). Machine has Node 26.
- Flutter 3.50 stable, Dart ≥ 3.14. **Material widgets are imported from `package:material_ui/material_ui.dart`**
  (Flutter 3.50 split Material out; the template already does this).
- OAuth redirect must reach the laptop server: Twitch only allows `http://localhost` or HTTPS. Demo on the
  **iOS Simulator** (shares the Mac's `localhost`) or expose the server through an ngrok HTTPS URL
  (`PUBLIC_BASE_URL`).

## 10. Left to the builder

Exact widget layout and spacing, copy wording, page sizes, which Twitch channels appear (whatever the demo
account follows), how many followed channels to poll (plan says 20).
