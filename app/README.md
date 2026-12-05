# Confluo – Flutter app

One feed for Facebook, Instagram, X, Mastodon and Bluesky, ordered by date/time and filterable by date, author, account and platform. The theme is white and sea blue, with original One Piece / Naruto inspired icons.

## Run

```bash
cd app
flutter pub get
cp config.example.json config.json            # optional: client ids for OAuth login
flutter run --dart-define-from-file=config.json
# web with a fixed port (needed for OAuth redirects):
flutter run -d chrome --web-port 5000 --dart-define-from-file=config.json
```

No keys? Tap **Try the demo crew** on the welcome screen to see the full app with sample data. Mastodon and Bluesky also work without any developer setup.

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
  services/    ApiClient, OAuth (PKCE), AccountStore, FeedAggregator
    sources/   facebook, instagram, x, mastodon, bluesky, demo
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

## Docs

- [Linking the APIs](../docs/API_INTEGRATION_GUIDE.md)
- [Free and paid APIs with prices](../docs/API_PRICING.md)
