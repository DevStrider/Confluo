# Hand-made edge fixtures

These files are **hand-made**, not captured from a real account. They follow the
response shapes in the official API documentation:

- `instagram-media.json`: `GET graph.instagram.com/v27.0/me/media` (Instagram API with Instagram Login)
- `mastodon-home.json`: `GET /api/v1/timelines/home` (an array of Mastodon `Status` entities)

They pin edge cases that a single real capture may not contain:
- an Instagram image, a carousel with `children`, a video with `media_url`, and a video
  without `media_url` (licensed audio)
- a Mastodon plain post, a boost, a content warning with sensitive video, a `gifv`, media
  whose `url` is still `null` (processing), an `audio` attachment, an Arabic + emoji post,
  and a status missing `created_at`

All data is fake: invented ids and names (`user_<n>`, `User <n>`) and
`.example.invalid` URLs. No real person or account appears here.

Real, anonymised fixtures (`server/test/fixtures/instagram-media.json` and
`server/test/fixtures/mastodon-home.json`) will be added by the real-API probe
(`npm run probe`, plan Task 7). Once they exist, the normaliser tests run against
them as well.
