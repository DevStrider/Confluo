# Linking Social Media APIs to Confluo

How the Flutter app (`app/`) talks to each network, and how to set up each developer account so that **Log in with …** works.

> **TL;DR**
> - Want a working demo today with no setup? Turn on **Demo crew** (Crew tab).
> - Want real, free data fast? Connect **Mastodon** (no setup at all) and **Bluesky** (app password).
> - The course needs **Meta + X**. Meta works in development mode for free; X costs money per post read (see [API_PRICING.md](API_PRICING.md)).

---

## 1. How the app is put together

```
 UI (Feed / Explore / Crew / Settings)
        │  Provider (ChangeNotifier)
        ▼
 AccountsController ── AccountStore ── shared_preferences (metadata)
        │                         └── flutter_secure_storage (tokens)
        ▼
 FeedController ── FeedAggregator ── fetches all accounts in parallel,
                          │          merges + de-duplicates + sorts by time,
                          │          collects per-account errors
                          ▼
                    SourceRegistry
     ┌──────────┬──────────┬────────┬──────────┬─────────┐
 Facebook   Instagram      X     Mastodon   Bluesky   (+ DemoSource)
 Graph API  graph.ig.com  API v2  REST API   AT Proto
```

Every network is one class in `app/lib/services/sources/` that implements `SocialSource`:

```dart
abstract class SocialSource {
  SocialPlatform get platform;
  bool get oauthAvailable;                    // is in-app login configured?
  List<CredentialField> get manualFields;     // token / instance / app password
  Future<SocialAccount> connectWithOAuth({String? instanceUrl});
  Future<SocialAccount> connectManually(ManualCredentials credentials);
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30});
}
```

Each source turns its network's JSON into the shared `Post` model, so the rest of the app never sees platform-specific payloads:

| `Post` field | Facebook | Instagram | X | Mastodon | Bluesky |
|---|---|---|---|---|---|
| `id` | `id` | `id` | `id` | `id` | `cid` |
| `text` | `message` / `story` | `caption` | `text` | `content` (HTML stripped) | `record.text` |
| `createdAt` | `created_time` | `timestamp` | `created_at` | `created_at` | `indexedAt` |
| `authorName` | `from.name` | account name | `includes.users[].name` | `account.display_name` | `author.displayName` |
| `media` | `full_picture` | `media_url` / `thumbnail_url` | `includes.media[]` | `media_attachments[]` | `embed.images[]` |
| likes / replies / shares | `reactions`, `comments`, `shares` | `like_count`, `comments_count` | `public_metrics` | `favourites_count`, `replies_count`, `reblogs_count` | `likeCount`, `replyCount`, `repostCount` |

### Two ways to connect every account

1. **OAuth in a browser sheet** (`flutter_web_auth_2`): the app opens the network's login page, the network redirects to `confluo://oauth-callback` (mobile) or `http://localhost:<port>/auth.html` (web), and the app reads the `code` / `token` from that URL. X and Mastodon use **PKCE**, and every flow checks a random **`state`** value.
2. **Manual**: paste an access token (Facebook, Instagram, X, Mastodon) or enter a handle + app password (Bluesky). This is the fastest path for a course demo, and it is the only path for Instagram unless you add a token-exchange backend (see §3.2).

---

## 2. Configure the app

Public client ids are passed at build time. Copy the example and fill in what you have; empty values simply disable that login button.

```bash
cd app
cp config.example.json config.json      # config.json is git-ignored
flutter pub get
flutter run --dart-define-from-file=config.json
```

| Key | Used by | Where to get it |
|---|---|---|
| `META_APP_ID` | Facebook Login | Meta app dashboard → App settings → Basic |
| `INSTAGRAM_APP_ID` | Instagram login | Meta app → Instagram → API setup with Instagram login |
| `X_CLIENT_ID` | X login | X developer console → your app → Keys and tokens → OAuth 2.0 Client ID |
| `META_GRAPH_VERSION` | Facebook | Defaults to `v23.0`. Use the newest version shown in your dashboard |
| `MASTODON_INSTANCE` | Mastodon | Default instance shown in the connect form |
| `BLUESKY_SERVICE` | Bluesky | `https://bsky.social` unless you self-host a PDS |
| `TOKEN_EXCHANGE_URL` | Instagram login | Your backend endpoint (see §3.2). Leave empty to use manual tokens |
| `OAUTH_REDIRECT_URI` | all OAuth | Override only if you need a different redirect |

**Never put a client *secret* in `config.json`.** Anything compiled into a Flutter app can be extracted from the APK/IPA/JS bundle.

### Redirect URIs to register in each developer portal

| Platform you run on | Redirect URI | Notes |
|---|---|---|
| Android / iOS | `confluo://oauth-callback` | Android: `CallbackActivity` is already in `AndroidManifest.xml` |
| Web (Chrome) | `http://localhost:5000/auth.html` | Run with `flutter run -d chrome --web-port 5000` so the port is fixed. `web/auth.html` is included |
| Windows desktop | use manual tokens | `flutter_web_auth_2` on Windows only supports `http://localhost:<port>` callbacks via a webview; manual connect is simpler |

---

## 3. Platform by platform

### 3.1 Facebook (Meta Graph API) — free

**What you get:** the logged-in user's own timeline posts (`GET /me/posts`). Meta does **not** offer the News Feed through any public API.

1. Go to <https://developers.facebook.com/apps> → **Create app** → use case **Authenticate and request data from users with Facebook Login**.
2. Add the **Facebook Login** product. Under *Settings → Valid OAuth Redirect URIs* add `http://localhost:5000/auth.html` (web). Facebook requires `https` redirects except for `localhost`, so for **mobile** either use the manual token or add the official SDK (`flutter_facebook_auth`).
3. Under *App Review → Permissions*, add **`user_posts`** (and `public_profile`). While the app is in **Development mode**, these work without review for anyone with a role on the app (Admin / Developer / Tester), which covers the team.
4. Put the App ID in `META_APP_ID`.
5. **Quick token for the demo:** Graph API Explorer (<https://developers.facebook.com/tools/explorer>) → pick your app → *Generate Access Token* with `user_posts` → paste it into Crew → Facebook → *Access token*. Explorer tokens last about an hour; exchange for a 60-day token if needed:
   ```
   GET https://graph.facebook.com/v23.0/oauth/access_token
       ?grant_type=fb_exchange_token&client_id=APP_ID&client_secret=APP_SECRET&fb_exchange_token=SHORT_TOKEN
   ```
   (Run that from a terminal or backend, not from the app, because it needs the secret.)

Endpoints used: `GET /me?fields=id,name,picture`, `GET /me/posts?fields=id,message,story,created_time,full_picture,permalink_url,from,reactions.summary(total_count),comments.summary(total_count),shares`.

### 3.2 Instagram (Instagram API with Instagram Login) — free

**What you get:** the account's own posts (`GET /me/media`). The old *Basic Display API* (personal accounts) was shut down in December 2024. The account must be **Business** or **Creator** (switching is free in the Instagram app: Settings → Account type and tools).

1. In the same Meta app, add the **Instagram** product → **API setup with Instagram login**.
2. Under *Generate access tokens*, add your Instagram account as a tester and accept the invite in Instagram (Settings → Website permissions → Apps and websites → Tester invites).
3. Click **Generate token** → paste it into Crew → Instagram. Tokens last 60 days. Refresh one with `GET https://graph.instagram.com/refresh_access_token?grant_type=ig_refresh_token&access_token=TOKEN`.
4. *(Optional, in-app login)* Instagram's code → token exchange requires the **app secret**, so it must run on a server. Register `confluo://oauth-callback` / `http://localhost:5000/auth.html` as redirect URIs, set `INSTAGRAM_APP_ID`, and point `TOKEN_EXCHANGE_URL` at an endpoint like this:

   ```js
   // Node/Express. The app POSTs { platform, code, redirect_uri }
   app.post('/oauth/exchange', async (req, res) => {
     const { code, redirect_uri } = req.body;
     const shortRes = await fetch('https://api.instagram.com/oauth/access_token', {
       method: 'POST',
       body: new URLSearchParams({
         client_id: process.env.IG_APP_ID,
         client_secret: process.env.IG_APP_SECRET,
         grant_type: 'authorization_code',
         redirect_uri, code,
       }),
     }).then(r => r.json());
     const long = await fetch('https://graph.instagram.com/access_token?' + new URLSearchParams({
       grant_type: 'ig_exchange_token',
       client_secret: process.env.IG_APP_SECRET,
       access_token: shortRes.access_token,
     })).then(r => r.json());
     res.json({ access_token: long.access_token, expires_in: long.expires_in });
   });
   ```

Endpoints used: `GET /me?fields=user_id,username,name,profile_picture_url`, `GET /me/media?fields=id,caption,media_type,media_url,thumbnail_url,permalink,timestamp,username,like_count,comments_count`.

### 3.3 X (Twitter API v2) — paid per use

**What you get:** the user's home timeline (`GET /2/users/:id/timelines/reverse_chronological`), merged with expanded authors and media.

1. Sign in at the X developer console (<https://console.x.com>, formerly developer.x.com) → create a **Project** and an **App**.
2. *User authentication settings* → enable **OAuth 2.0**, type **Native App** (a public client, so no secret is needed), permissions **Read**.
3. Callback URIs: `confluo://oauth-callback` and `http://localhost:5000/auth.html`. Website URL: your repo URL.
4. Copy the **OAuth 2.0 Client ID** into `X_CLIENT_ID`.
5. **Add credits.** X has no free read tier for new developers; each post read is billed (see [API_PRICING.md](API_PRICING.md)). Without credits the timeline call fails. The app shows X's error message in a banner (or "X needs a paid API plan" on HTTP 402) while the other feeds keep working.

Scopes: `tweet.read users.read offline.access`. `offline.access` gives a refresh token; `XSource` refreshes automatically when the 2-hour access token expires.

**Keep demo costs low:** the app requests 30 posts per refresh. At about $0.005 per post, a 20-refresh demo costs about $3. Lower `perAccount` in `FeedAggregator.fetchAll` if needed.

### 3.4 Mastodon — free, zero setup

Nothing to register. On **Log in with Mastodon** the app:

1. registers itself on the chosen instance (`POST /api/v1/apps`), which returns a client id/secret for this install only;
2. opens `/oauth/authorize` with PKCE;
3. exchanges the code at `/oauth/token` and reads `GET /api/v1/timelines/home`.

Manual alternative: on your instance → *Preferences → Development → New application* (scope `read`) → copy *Your access token*.

### 3.5 Bluesky (AT Protocol) — free

1. Bluesky app → *Settings → Privacy and security → App passwords → Add*.
2. Crew → Bluesky → enter your handle (`name.bsky.social`) and the app password.

The app calls `com.atproto.server.createSession`, then `app.bsky.feed.getTimeline`. Access JWTs last about 2 hours; `BlueskySource` refreshes them with `com.atproto.server.refreshSession` and saves the new tokens.

---

## 4. Adding another network

1. Add a value to `SocialPlatform` (`app/lib/models/social_platform.dart`).
2. Create `app/lib/services/sources/<name>_source.dart` implementing `SocialSource`, mapping its JSON to `Post`.
3. Register it in `SourceRegistry` (`app/lib/services/feed_aggregator.dart`).
4. Add a one-line description in `AccountsScreen._descriptions` and a handle in `DemoSource.demoAccounts`.
5. Add a parser test with `MockClient` (see `app/test/sources_test.dart`).

Good free candidates: Threads, Reddit, YouTube, Tumblr, Pixelfed (Mastodon-compatible API), RSS. See [API_PRICING.md](API_PRICING.md).

---

## 5. Errors, limits and security

| HTTP | `ApiErrorKind` | What the user sees |
|---|---|---|
| 401 / 403 | `unauthorized` | Banner + **Reconnect**, red badge on the Crew tab |
| 402 | `paymentRequired` | "needs a paid API plan" |
| 429 | `rateLimited` | "rate limit reached, try again later" |
| 5xx | `server` | platform error message |
| timeout / no network | `timeout`, `network` | "Could not reach …" |

- One failing account never empties the feed: the aggregator returns the other accounts' posts plus a list of `AccountError`s.
- Tokens live in the OS keychain/keystore (`flutter_secure_storage`); account metadata lives in `shared_preferences`.
- PKCE + `state` on every authorization-code flow; no client secrets in the app.
- Meta's Graph API takes the token as an `access_token` query parameter (Meta's documented style). Every other source sends `Authorization: Bearer`.

### Team backend (optional)

The `feature/confluo-implementation` branch has a Node.js backend (Instagram + Mastodon) with its own contract in `docs/API.md`. To use it from Flutter, add a `BackendSource` that calls `GET /api/feed` with the session token and maps its posts to `Post`. The UI, filters and aggregator stay the same.
