# Demo script (≤ 5 minutes, screen-recorded)

Every step uses **real** data. Rehearse twice before recording.

## Before recording
- [ ] Post something new on both the team Instagram and the team Mastodon account. Make sure the Mastodon home feed has a photo post, a video, a GIF and a content-warning post.
- [ ] `npm start` and the ngrok tunnel are running. `curl https://<domain>/health` returns `{"status":"ok"…}`.
- [ ] Instagram token is not near expiry (Accounts screen shows "Connected").
- [ ] Note the post count: `sqlite3 server/data/confluo.db "select platform, count(*) from posts group by 1"`.
- [ ] Simulator recording: `xcrun simctl io booted recordVideo demo.mov` (or QuickTime for a real iPhone).

## Script
1. **Pair** (10 s): `npm run pair -- --device "Demo iPhone"` → type the code in the app.
2. **Connect** (40 s): Accounts → Connect Instagram (real login sheet) → Connect Mastodon. Point out that the token never reaches the phone.
3. **Merged feed** (30 s): scroll. Show Instagram and Mastodon cards side by side, newest first, with distinct colours and logos.
4. **Media** (40 s): a photo, a swipeable carousel, a playing video, a looping GIF, a content-warning post ("Show more") and a blurred sensitive image.
5. **Cooldown** (10 s): pull to refresh, then pull again **immediately**. The second shows "Up to date" (HTTP 429 from the backend, no platform calls).
6. **No duplicates** (30 s): wait more than 30 s and pull again. Open Diagnostics: the last run shows `inserted 0, updated N`. Run the `sqlite3 … count(*)` command again: same count.
7. **Filters** (40 s): Today, then Mastodon only, then a single author. Show the filter badge count.
8. **Error handling** (20 s): turn on airplane mode (or stop the tunnel) and pull. The banner appears and the feed stays, with no crash. Turn it back on and pull to recover.
9. **Diagnostics** (40 s): explain per-platform endpoint, HTTP status, latency, bytes and attempts, then the app→backend DNS/connect/TLS/TTFB, "reused" connections and protocol.
10. **Database** (20 s): `sqlite3 server/data/confluo.db ".schema posts"` and the count query.

## Questions every team member must answer without notes
- What happens, end to end, when I pull to refresh?
- Why can't a refresh create duplicates?
- How does the app prove it is allowed to call the backend?
- Why does the Instagram token never reach the phone?
- What does the cursor in `/api/feed` contain, and why not use page numbers?
