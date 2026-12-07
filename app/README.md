# Confluo – Flutter app

One feed for Twitch and Tumblr, ordered by date/time and filterable by date, author, account and platform. The theme is white and sea blue, with original One Piece / Naruto inspired icons.

## Run

```bash
cd app
flutter pub get
flutter run
```

Tap **Try the demo crew** on the welcome screen to see the full app with sample data.

The defaults fit the iOS Simulator with the server on the same Mac. To change them, copy `config.example.json` to `config.json`, edit it and run `flutter run --dart-define-from-file=config.json`:

| Key | What it is | Default |
|---|---|---|
| `API_BASE_URL` | Address of the Confluo server | `http://localhost:3000` |
| `TWITCH_EMBED_PARENT` | Domain given to Twitch's embedded player | `localhost` |

There are no API keys in the app; they live in `server/.env`.

## Test

```bash
flutter analyze
flutter test
```

## Structure

```
lib/
  core/        theme (colors, ThemeData), config (dart-define keys), widgets (waves, icons, loader)
  models/      SocialPlatform, SocialAccount, Post, FeedFilter
  services/    ApiClient, AccountStore, FeedAggregator
    sources/   demo (offline sample posts)
  state/       AccountsController, FeedController (provider / ChangeNotifier)
  ui/          home_shell (bottom nav), feed, explore, accounts, settings, welcome
assets/icons/  original SVG icon set + logo (see assets/icons/README.md)
tool/          render_app_icon.py (launcher icon artwork)
```

| Tab | Icon | What it does |
|---|---|---|
| Feed | ship's wheel | Merged timeline, pull to refresh, filter sheet (kunai), post details |
| Explore | log pose | Search, posts per platform, most active authors |
| Crew | straw hat | Connect / disconnect accounts, demo crew toggle |
| Settings | scroll | Refresh, clear filters, wipe tokens, about |
