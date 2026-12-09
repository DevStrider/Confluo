# Confluo
A unified social media aggregator: log in with **Twitch** and **Tumblr** and see both feeds merged into one chronological, filterable timeline.

```
Flutter app (app/)  ──JSON──▶  Node.js server (server/)  ──OAuth2 + REST──▶  Twitch Helix, Tumblr v2
   session token only            tokens, SQLite database
```

## Running the server

The server in `server/` logs in to Twitch and Tumblr, fetches posts and stores them in a SQLite database. It needs Node.js 22.13 or newer.

```bash
cd server
cp .env.example .env    # first time only: then fill in the 4 keys (ask the team; never commit .env)
npm install
npm start               # http://localhost:3000
npm test
```

Refresh fetches the **latest** posts (chronological), not the most popular.

## Flutter app

The client lives in [`app/`](app/README.md) and needs Flutter 3.50 or newer. It shows Twitch VODs and clips and your Tumblr dashboard in one feed, ordered by date/time, with filters by date, platform, account and author.

```bash
cd app
flutter pub get
flutter run          # server on http://localhost:3000
```

**Android emulator:** run `adb reverse tcp:3000 tcp:3000` once after the emulator starts. The emulator's `localhost:3000` then reaches the laptop, which the Twitch/Tumblr login redirect (`http://localhost:3000/auth/.../callback`) needs as well.

**Real iPhone** (same Wi-Fi as the Mac; use a home network or hotspot, because others on it can reach the server too): choose your team under Signing & Capabilities in Xcode, then

```bash
cd server && npm run phone
cd app && flutter run --release --dart-define=API_BASE_URL=http://$(scutil --get LocalHostName).local:3000
```

Allow incoming connections on the Mac and Local Network on the iPhone when asked.

No server? Tap **Try the demo crew** on the welcome screen to see the whole app with sample data.
