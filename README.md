# Confluo

Confluo is a social media integrator: one iPhone app that shows **Instagram** and **Mastodon** posts in a single feed, newest first, with filters by date, author and account. It also has a network diagnostics screen.

NETW903 Project #1, Winter 2026.

| Part | Technology | Folder |
|---|---|---|
| iOS app | Swift 6, SwiftUI, iOS 17+, XcodeGen | `ios/` |
| Backend | Node.js 24 LTS, Express 5, SQLite (`node:sqlite`) | `server/` |
| Docs | Architecture, API contract, security, setup, demo | `docs/` |

Start with **`docs/ARCHITECTURE.md`**, which explains how everything fits together. The API between the app and the backend is in **`docs/API.md`**.

## Run it

One-time setup (accounts, Meta app, tunnel) is described in **`docs/SETUP.md`**.

```bash
export PATH="/opt/homebrew/opt/node@24/bin:$PATH"   # Node 24
cd server && npm ci && cp .env.example .env          # then fill in .env
npm start                                            # backend on http://localhost:3000
```

In a second terminal, expose the backend over https (the URL must match `PUBLIC_URL` in `.env`):

```bash
ngrok http --url=<your-static-domain>.ngrok-free.app 3000
```

Pair a phone. Run this, then type the printed code into the app:

```bash
cd server && npm run pair -- --device "My iPhone"
```

Build the app:

```bash
cd ios && cp Confluo/Config.example.xcconfig Confluo/Config.xcconfig   # set API_BASE_URL to your https URL
xcodegen && open Confluo.xcodeproj
```

## Tests

```bash
cd server && npm test
```

```bash
cd ios && xcodegen && xcodebuild test -project Confluo.xcodeproj -scheme Confluo -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

If `xcode-select` still points at the Command Line Tools, prefix Xcode commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## Useful backend commands

| Command | What it does |
|---|---|
| `npm run pair -- --device "Name"` | One-time pairing code (10 minutes, single use) |
| `npm run sessions -- list` / `revoke <id>` / `revoke-all` | See and log out paired devices |
| `npm run probe -- mastodon` / `instagram` | Check the real APIs and capture anonymised test fixtures |
