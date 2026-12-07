# Confluo: a (Social) Media Integrator

**NETW903 Networks and Services, Winter 2026, Project #1**

> **TODO (team):** fill in names and IDs in §1 and §11, add the screenshots in §8, then export this file to PDF.

## 1. Overview and team

Confluo is a mobile app that lets a user log in with **Twitch** and **Tumblr** and read both in **one feed ordered by date and time**. The feed can be filtered by date, platform, account and author, refreshed to fetch the latest posts, and it shows photos, videos and Twitch VODs/clips inside the app.

| Member | ID |
|---|---|
| TODO | TODO |

## 2. Platforms and why we chose them

| Platform | What a "post" is in Confluo | API |
|---|---|---|
| **Twitch** | A past broadcast (VOD) or a clip from a channel the user follows | Twitch Helix (OAuth2) |
| **Tumblr** | A post on the user's dashboard (blogs they follow) | Tumblr API v2, NPF format (OAuth2) |

Both have free APIs with a real OAuth2 login and give a feed of *other people's* posts, which is what a feed integrator needs.

**Why not Instagram or Facebook:** Meta shut down the Instagram Basic Display API in December 2024. The remaining Instagram API only returns the logged-in *professional* account's **own** media, not a feed of accounts it follows, and needs a Business/Creator account plus Meta app review. Facebook's Graph API likewise no longer exposes a user's news feed. **X** charges for read access to timelines.

## 3. Architecture and data flow

```
┌────────────────┐  HTTP / JSON  ┌───────────────────────────┐   OAuth2 + REST   ┌─────────────┐
│ Flutter app    │ ────────────▶ │ Node.js + Express server  │ ────────────────▶ │ Twitch Helix│
│ (app/)         │ ◀──────────── │  routes → services →      │ ────────────────▶ │ Tumblr v2   │
│ session key in │               │  platform clients/mappers │                   └─────────────┘
│ secure storage │               │        │                  │
└────────────────┘               │        ▼                  │
                                 │  SQLite (node:sqlite)     │
                                 └───────────────────────────┘
```

**Platform API → backend → database → app UI**

1. **Login.** The app asks the server for an anonymous session (`POST /api/session`) and stores the session key. It opens `GET /auth/<platform>/start?session=…` in a browser sheet. The server runs the OAuth2 authorization-code flow with a one-time `state` value, swaps the code for tokens, saves them in `accounts`, and redirects to `confluo://auth?platform=…&status=ok`. The app closes the sheet and lists the account.
2. **Refresh.** Pulling down calls `POST /api/feed/refresh`. For each linked account the server renews an expired token, fetches the latest posts (Twitch: VODs and recent clips of up to 20 followed channels; Tumblr: two dashboard pages of 20), maps each platform's JSON into one shared post shape, and **upserts** it into SQLite. Each platform is fetched on its own, so one failing does not stop the other.
3. **Read.** The app loads `GET /api/feed?limit=300`, which runs `SELECT … ORDER BY created_at DESC` on the posts linked to this user, with their media.
4. **Display.** The app merges the posts, applies the filter, and shows each one as a card with the platform's colour stripe and logo.

## 4. Database

SQLite through Node's built-in `node:sqlite`. Every query uses prepared statements with `?` placeholders.

| Table | Holds |
|---|---|
| `users` | One row per app install |
| `sessions` | Session key → user (what the app sends as `Authorization: Bearer …`) |
| `accounts` | Linked Twitch/Tumblr account per user, with OAuth access/refresh tokens; `UNIQUE(user_id, platform)` |
| `posts` | Every fetched post once: id, platform, platform post id, kind, author, title, text, link, timestamp; `UNIQUE(platform, platform_post_id)` |
| `media` | Photos / videos / embeds of a post, in order (URL, thumbnail, size) |
| `user_posts` | Which user's feed a post belongs to |

**When each statement runs**

| Statement | When |
|---|---|
| `INSERT` into `posts` + `media` | On refresh, for a post never seen before |
| `UPDATE` `posts`, replace its `media` | On refresh, for a post already stored (title, text or media may have changed) |
| `INSERT OR IGNORE` into `user_posts` | On refresh, to link the post to this user's feed |
| `SELECT` | Every time the app loads the feed |
| `DELETE` from `media` | On refresh, for a post already stored: its old media rows are removed and the current ones inserted |
| `DELETE` from `accounts` and `user_posts` | When an account is unlinked, or replaced by logging in with a different one (its posts leave that user's feed). Rows in `posts` are never deleted |

**No duplicates.** A post is identified by `(platform, platform_post_id)`, which is `UNIQUE`. Refresh looks the post up first and updates it instead of inserting a second row. Refreshing twice leaves the row count unchanged. The second refresh reports `inserted: 0`, and the app says *"0 new posts · N shadow clones dispelled"*. This is covered by the tests `upsert twice keeps one row` and `refresh twice does not duplicate`.

## 5. Refresh choice: latest posts

Refresh fetches the **latest** posts (chronological), not the most popular. Twitch VODs are requested sorted by time. Twitch can only sort clips by views, so the server asks for up to 100 clips per channel from the last 7 days, sorts them by date and keeps the newest 5. The Tumblr dashboard is chronological by nature.

## 6. Security

- Client IDs and secrets live only in `server/.env`, which is git-ignored. `server/.env.example` lists the names with empty values.
- The Twitch/Tumblr access and refresh tokens never leave the server. The app keeps only an opaque session key, stored in the OS keychain/keystore (`flutter_secure_storage`).
- OAuth uses a one-time, expiring `state` value against CSRF, and the token exchange happens server to server.
- The server accepts local connections only, and a renewed token is never saved onto another account.

## 7. Error handling

| Situation | What happens |
|---|---|
| Phone offline / server stopped | Posts already on screen stay; orange chakra banner *"Chakra connection lost: Confluo server unreachable. Showing saved posts."* with Retry. No crash. |
| One platform fails (5xx, timeout) | The other platform is still saved; the server answers 200 with an `errors` entry; the app shows a banner for that platform only |
| Access token expired | The server renews it with the refresh token automatically; if that fails, the banner says *"Login expired. Reconnect Tumblr."* with a Reconnect button |
| Dead image/video URL | The card still renders with *"Media unavailable"* and *"Open original"* |
| Twitch's player refuses a video | The player shows Twitch's own message, and the "Open on Twitch" button opens the VOD/clip there |
| Tumblr post the app cannot render (link, audio, poll) | Its title/question becomes text; if nothing is left, the card says it can only be seen on Tumblr |

## 8. Features

> **TODO (team):** add one screenshot under each bullet.

- **Welcome screen** with the demo crew (works without the server).
- **Crew tab**: log in with Twitch and Tumblr, disconnect.
- **Merged feed** from both platforms, newest first, each card with the platform's logo and colour stripe (Twitch purple `#9146FF`, Tumblr navy `#001935`).
- **Media**: swipeable Tumblr photo sets with a "1/4" counter, inline Tumblr video playback, Twitch VODs and clips in Twitch's player.
- **Filters**: date range, platform, account, author (tap a name), free text, oldest/newest first.
- **Explore tab**: posts per platform and most active authors.
- **Theme**: white and Grand-Line sea blues with original One Piece / Naruto-inspired SVG icons drawn for the project (ship's wheel, log pose, straw hat, kunai, headband, ramen), an orange shuriken pull-to-refresh and the "shadow clones dispelled" message after a refresh.

## 9. Tools

Flutter 3.50 / Dart 3.14 (`material_ui`, `provider`, `http`, `flutter_secure_storage`, `flutter_web_auth_2`, `video_player`, `webview_flutter`), Node.js 22+/26 with Express 5 and built-in `node:sqlite` and `node:test`, SQLite, VS Code, Android Studio (emulator), Xcode iOS Simulator, Git and GitHub.

## 10. Where filtering happens

Filtering runs **in the app** (`FeedFilter.apply`) on the posts loaded from the database. It is instant, needs no extra request per filter change, and keeps working on the loaded posts when the server is offline. The server only returns the user's latest posts, newest first.

## 11. Who did what

| Member | Parts |
|---|---|
| TODO | TODO |

## 12. Testing

- Server: 112 automated tests (`cd server && npm test`): repositories, OAuth, token refresh, both platform clients and mappers against recorded API responses, and every HTTP route.
- App: 104 automated tests (`cd app && flutter test`): models, backend client, login controller, feed aggregation and refresh summary, offline handling, filters, media widgets, and a full welcome → demo widget test. `flutter analyze` reports no issues.
- By hand, with real Twitch and Tumblr accounts (iOS Simulator): login and logout, three refreshes in a row (252 rows before and after), server stopped, expired login, dead image link, combined filters and media. No internet was simulated in the server. On the Android emulator: the demo feed, and a Twitch VOD plus 11 clips in the player.
