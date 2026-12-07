# Confluo – Flutter app

One feed for Twitch (VODs and clips from channels you follow) and Tumblr (your dashboard), ordered by date/time and filterable by date, platform, account and author. The theme is white and sea blue, with original One Piece / Naruto inspired icons.

The app never sees a Twitch or Tumblr token. It keeps only a Confluo session key; the server in `../server` runs the logins, fetches the posts and stores them in its database.

## Run

Start the server first (see the main README), then:

```bash
cd app
flutter pub get
cp config.example.json config.json            # optional: server address, Twitch embed parent
flutter run --dart-define-from-file=config.json
```

On the Android emulator, run `adb reverse tcp:3000 tcp:3000` once after it starts, so `localhost:3000` inside the emulator reaches the laptop. The login redirect from Twitch/Tumblr goes to `http://localhost:3000/...` too, so `10.0.2.2` is not enough.

No server? Tap **Try the demo crew** on the welcome screen to see the full app with sample data.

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
  services/    BackendClient (every call to the server), AccountStore (session key), FeedAggregator
    sources/   demo (offline sample data)
  state/       AccountsController, FeedController (provider / ChangeNotifier)
  ui/          home_shell (bottom nav), feed (+ media: photos, video, Twitch player), explore, accounts, settings, welcome
assets/icons/  original SVG icon set + logo (see assets/icons/README.md)
tool/          render_app_icon.py (launcher icon artwork)
```

| Tab | Icon | What it does |
|---|---|---|
| Feed | ship's wheel | Merged timeline, pull to refresh, filter sheet (kunai), post details |
| Explore | log pose | Search, posts per platform, most active authors |
| Crew | straw hat | Log in to Twitch / Tumblr, disconnect, demo crew toggle |
| Settings | scroll | Refresh, clear filters, disconnect everything, about |
