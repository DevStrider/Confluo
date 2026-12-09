![Confluo: Twitch + Tumblr, one timeline](https://github.com/DevStrider/Confluo/raw/main/docs/images/banner.png)

<p align="center">
  <b>Log in with Twitch and Tumblr and read both in one feed, ordered by date and time.</b><br>
  Course Project #1 for NETW903 Networks and Services, German University in Cairo, Winter 2026.
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#tests">Tests</a> ·
  <a href="Report.pdf">Report</a>
</p>

---

Confluo merges **Twitch** VODs and clips from the channels you follow with the posts on your **Tumblr** dashboard into a single timeline. You log in with your real accounts, the feed is sorted by date and time, and you can filter it by date, platform, account and author. Photos, videos and Twitch streams play right inside the app.

## Features

| Feature | What it does |
| --- | --- |
| **Real logins** | OAuth 2.0 login on Twitch's and Tumblr's own pages. Confluo never sees your password. |
| **One merged feed** | Both platforms in one list, newest or oldest first, each post marked with its platform's logo and colour. |
| **Filters** | Date range, platform, account and author, plus free-text search. Tap an author's name to see only their posts. |
| **No duplicates** | Pull to refresh fetches the latest posts. Every post is stored once, however often you refresh. |
| **Media in the app** | Swipeable Tumblr photo sets, inline Tumblr videos, Twitch VODs and clips in Twitch's own player. |
| **Explore** | Search, post counts per platform and the most active authors. |
| **Fails gracefully** | If one platform or the server is down, the rest keeps working and a banner says what went wrong. |
| **Demo mode** | *Try the demo crew* shows the whole app with sample posts, no server or accounts needed. |
| **Its own look** | White and sea blue, with original One Piece and Naruto inspired icons drawn for the project. |

## How it works

![Architecture: the Flutter app talks only to the Confluo server, which talks to Twitch and Tumblr and stores posts in SQLite](https://github.com/DevStrider/Confluo/raw/main/docs/report/latex/figures/architecture.png)

Confluo is a three-tier system:

1. **Flutter app** (`app/`) runs on Android and iOS. It talks only to the Confluo server and keeps nothing but a random session key in the phone's secure storage.
2. **Confluo server** (`server/`) is a Node.js + Express REST API that acts as a gateway. It runs the OAuth 2.0 logins, keeps the Twitch and Tumblr tokens, calls both APIs over HTTPS and stores the results.
3. **Twitch Helix and Tumblr v2 APIs** are the data sources.

A refresh goes **platform API → server → database → app**. The server fetches both platforms in parallel, converts Twitch's flat JSON and Tumblr's block-based Neue Post Format into one common post format, and saves it in SQLite. The app then loads the feed and filters it on the device, so changing a filter needs no network request.

### Logging in

![OAuth 2.0 login sequence between the app, the browser sheet, the Confluo server and Twitch or Tumblr](https://github.com/DevStrider/Confluo/raw/main/docs/report/latex/figures/oauth-sequence.png)

The login uses the OAuth 2.0 authorization code flow. The app opens the platform's login page in a browser sheet, the server checks a one-time `state` value against forged callbacks, and the code is swapped for tokens server to server, so the client secret and the tokens never reach the phone.

### REST API

| Method and path | Purpose |
| --- | --- |
| `POST /api/session` | Creates an anonymous session for the app |
| `GET /api/me` | Lists the linked accounts (never their tokens) |
| `DELETE /api/accounts/:platform` | Unlinks Twitch or Tumblr and removes its posts from the feed |
| `GET /auth/:platform/start` | Starts the OAuth 2.0 login |
| `GET /auth/:platform/callback` | Finishes the login and returns to the app |
| `POST /api/feed/refresh` | Fetches the latest posts from every linked platform |
| `GET /api/feed` | Reads the feed, newest first, with paging |
| `GET /health` | Liveness check |

### Database

Six SQLite tables: `users`, `sessions`, `accounts` (linked logins and their tokens), `posts`, `media` and `user_posts`. A post is unique by `(platform, platform_post_id)`, so refreshing never creates duplicates, and each platform's posts are saved in one transaction.

The full design, including error handling and security, is in the [project report](Report.pdf).

## Tech stack

| Part | Technology |
| --- | --- |
| Mobile app | Flutter 3.50 (Dart), Provider, `http`, `flutter_web_auth_2`, `flutter_secure_storage`, `video_player`, `webview_flutter` |
| Server | Node.js 22.13+, Express 5 |
| Database | SQLite through Node's built-in `node:sqlite` |
| Login | OAuth 2.0 authorization code flow |
| Tests | `node:test` + `supertest` (server), `flutter_test` (app) |

## Getting started

### 1. Prerequisites

- [Node.js](https://nodejs.org) 22.13 or newer
- [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer
- Xcode (iOS Simulator) or Android Studio (Android device or emulator)

### 2. Register your own Twitch and Tumblr apps

The server needs a client ID and secret for each platform.

| Platform | Where | Redirect / callback URL to register |
| --- | --- | --- |
| Twitch | [dev.twitch.tv/console/apps](https://dev.twitch.tv/console/apps) | `http://localhost:3000/auth/twitch/callback` |
| Tumblr | [tumblr.com/oauth/apps](https://www.tumblr.com/oauth/apps) | `http://localhost:3000/auth/tumblr/callback` |

### 3. Run the server

```bash
cd server
cp .env.example .env      # then fill in the four keys from step 2
npm install
npm start                 # http://localhost:3000 (this computer only)
```

`.env` is git-ignored: never commit it.

### 4. Run the app

```bash
cd app
flutter pub get
flutter run
```

- **iOS Simulator:** works as is; it reaches the server at `localhost:3000`.
- **Android (USB or emulator):** run `adb reverse tcp:3000 tcp:3000` first, so the device's `localhost:3000` reaches your computer.
- **Real iPhone on the same Wi-Fi:** start the server with `npm run phone` (it then accepts connections from your local network, so use a network you trust), pick your team under Signing & Capabilities in Xcode, and run:

  ```bash
  flutter run --release --dart-define=API_BASE_URL=http://$(scutil --get LocalHostName).local:3000
  ```

No server? Tap **Try the demo crew** on the welcome screen.

## Tests

```bash
cd server && npm test          # 113 tests
cd app && flutter analyze      # static analysis, no issues
cd app && flutter test         # 108 tests
```

The server tests run against an in-memory database and recorded Twitch and Tumblr responses, so they need no network and no API keys.

## Project structure

```
confluo/
├── app/                  Flutter client
│   ├── lib/
│   │   ├── core/         theme, config, custom widgets and icons
│   │   ├── models/       Post, SocialAccount, FeedFilter, ...
│   │   ├── services/     BackendClient, FeedAggregator, secure storage, demo data
│   │   ├── state/        AccountsController, FeedController
│   │   └── ui/           feed, explore, crew (accounts), settings, welcome
│   └── test/
├── server/               Node.js + Express backend
│   ├── src/
│   │   ├── routes/       session, OAuth and feed endpoints
│   │   ├── auth/         OAuth 2.0 flow, state values, token renewal
│   │   ├── platforms/    Twitch and Tumblr clients and mappers
│   │   ├── services/     feed refresh
│   │   └── db/           SQLite schema and queries
│   └── test/
├── docs/                 report source (LaTeX) and images
├── Report.pdf            project report
└── Project Description.pdf
```

## Team

Built by **Abdelrahman Walid**, **Amr Mohsen**, **Mostafa Ahmed Rashwan**, **Yehia Nader** and **Abdelrahman El Abyad** for Course Project #1, "A (Social) Media Integrator", in NETW903 Networks and Services at the German University in Cairo, Winter 2026.

Twitch and Tumblr are trademarks of their owners; Confluo is a student project and is not affiliated with either.
