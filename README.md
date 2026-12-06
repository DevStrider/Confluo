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

The client lives in [`app/`](app/README.md): Facebook, Instagram, X, Mastodon and Bluesky in one feed, ordered by date/time, with filters by date, author and account.

```bash
cd app && flutter pub get && flutter run
```

- [API integration guide](docs/API_INTEGRATION_GUIDE.md): how to link each platform
- [API pricing](docs/API_PRICING.md): free APIs and what the paid ones cost
