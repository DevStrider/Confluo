# Social Media API Pricing (December 2026)

Which APIs Confluo can use for free, and what the well-known paid ones cost. Prices change often, so check each provider's page before you rely on a number. Third-party reports are marked as such.

## Free APIs that fit a feed aggregator

| API | What you can read | Free limits | Catch | In Confluo |
|---|---|---|---|---|
| **Mastodon** (any instance) | Home timeline, any public post | Default 300 requests / 5 min per account (instance-configurable) | None. Open protocol | ✅ `MastodonSource` |
| **Bluesky** (AT Protocol) | Following timeline, profiles, public posts | Generous per-IP / per-account rate limits; session creation is rate-limited per day | Use an app password, not the main password | ✅ `BlueskySource` |
| **Facebook Graph API** | User's own posts (`user_posts`), Pages you manage | Platform rate limits (about 200 calls per user per hour; usage is reported in `X-App-Usage` headers) | No News Feed. Public use of `user_posts` needs App Review; development mode is enough for the team | ✅ `FacebookSource` |
| **Instagram API with Instagram Login** | Business/Creator account's own media, comments, insights | Business Use Case rate limits (per account, per hour) | No personal accounts (Basic Display API shut down Dec 2024); token exchange needs the app secret | ✅ `InstagramSource` |
| **Threads API** (Meta) | User's own threads, replies, insights | Rate-limited per user | Own content only | ➕ candidate |
| **YouTube Data API v3** | Channel uploads, playlists, subscriptions | 10,000 quota units/day (a list call costs about 1 unit) | Quota increases need an audit | ➕ candidate |
| **Reddit API** | Home feed, subreddits, user posts | 100 queries/min per OAuth client (non-commercial) | Commercial use is paid (see below) | ➕ candidate |
| **Tumblr API** | Dashboard, blogs | about 1,000 requests/hour, 5,000/day | | ➕ candidate |
| **Pixelfed** | Home timeline (Mastodon-compatible API) | Instance-defined | Reuses `MastodonSource` with small changes | ➕ candidate |
| **RSS / Atom** | Any blog, news site or podcast | Unlimited | Not "social", but easy to merge | ➕ candidate |
| **Telegram Bot API** | Messages in channels/groups the bot is in | 30 msgs/s | Bot must be added to the channel | ➕ candidate |

## Paid or restricted APIs

| API | Model | Price | Notes |
|---|---|---|---|
| **X (Twitter) API v2** | **Pay-per-use** (credits) | **≈ $0.005 per post read**; ≈ $0.001 per owned resource read; ≈ $0.015 to create a post ($0.20 with a URL) *(third-party reports)* | Free, Basic and Pro are closed to new sign-ups. Legacy Basic ($200/mo) moved to pay-per-use in June 2026; legacy Pro ($5,000/mo) is being migrated after Sept 2026. Monthly read cap reported at 2–3 M posts, above which Enterprise is required |
| **X Enterprise** | Custom contract | Historically from ≈ $42,000/month | Full-archive search, firehose, high volume |
| **Reddit (commercial)** | Per call | ≈ $0.24 per 1,000 API calls | Free for non-commercial / academic use within limits |
| **LinkedIn** | Partner programs | No public price; approval required | No member feed API. Community Management API covers organisation pages only |
| **TikTok** | Display API free; Research API restricted | Free, but app review required | Display API: the user's own videos. Research API: approved academics only |
| **Pinterest API v5** | Free with approval | Trial → Standard access after review | User's own pins and boards |
| **Snapchat** | — | No public feed API | Only Login Kit / Creative Kit |
| **Meta Marketing API** | Free | Ad spend only | Ads data, not feeds |
| **Unified social APIs** (Ayrshare, Data365, Phyllo, Unipile, …) | Monthly subscription | Varies by plan; see each vendor's pricing page | One API for many networks. Useful if building per-network adapters is not an option |

## What this means for the project

- **Required pair (Meta + X):** Facebook *or* Instagram costs nothing. X is the only part that costs money. A full demo with about 20 refreshes of 30 posts costs about **$3** in X credits.
- **Fully free option:** Facebook/Instagram + Mastodon + Bluesky. All are implemented, so the merged feed, date ordering and filters can be shown with real data at zero cost.
- **Zero-setup option:** Demo crew (offline sample data for all five networks).

### Rough monthly X cost if the app were used daily

| Usage | Posts read / month | ≈ Cost at $0.005 |
|---|---|---|
| 1 user, 30 posts × 10 refreshes/day | 9,000 | $45 |
| 1 user, 30 posts × 3 refreshes/day | 2,700 | $13.50 |
| Course demo (one afternoon) | ~600 | $3 |

## Sources

- X pay-per-use rates and tier migration: [Blotato – X API pricing 2026](https://www.blotato.com/blog/twitter-api-pricing), [DEV Community – X API pricing 2026](https://dev.to/xcropio/twitter-x-api-pricing-2026-pay-per-use-rates-enterprise-and-cost-per-tweet-2eam), [OpenTweet – X API price table](https://opentweet.io/x-api-pricing), [Postzen – what a post costs](https://www.postzen.dev/blog/twitter-api-pricing), [Postproxy – all tiers](https://postproxy.dev/blog/x-api-pricing-2026/)
- Meta rate limits: [Graph API rate limiting](https://developers.facebook.com/docs/graph-api/overview/rate-limiting/), [Instagram Platform changelog](https://developers.facebook.com/documentation/instagram-platform/changelog.md)
- Instagram free access & limits (third-party summary): [Phyllo – Instagram API pricing](https://www.getphyllo.com/resource/instagram-apis-for-developers)
