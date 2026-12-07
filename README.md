# Confluo
A unified social media aggregator that seamlessly integrates multiple platforms into a single, chronological, and customizable feed.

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

The client lives in [`app/`](app/README.md): Twitch and Tumblr in one feed, ordered by date/time, with filters by date, author, account and platform.

```bash
cd app && flutter pub get && flutter run
```

No server or login yet? Tap **Try the demo crew** to see the app with sample posts.
