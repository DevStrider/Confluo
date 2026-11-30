# Team setup (people, not code)

These steps need a person: accounts, logins, a password for `sudo`. Nothing here should ever be pasted into git, chat or the code. Secrets go only into `server/.env` (git-ignored) and the team password manager.

| # | Step | Done by / date |
|---|---|---|
| 1 | **Point the command line at Xcode** (needs your password): `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`. Check: `xcodebuild -version` prints a version. Until then, prefix Xcode commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. | |
| 2 | **Node 24 + XcodeGen:** `brew install node@24 xcodegen` (already done on the main Mac). Use Node 24 with `export PATH="/opt/homebrew/opt/node@24/bin:$PATH"`. Check: `node -v` → `v24.x` (≥ 24.15). | |
| 3 | **Stable https URL:** create a free ngrok account, claim the free static domain in the ngrok dashboard, run `brew install ngrok`, then `ngrok config add-authtoken <token>` (the token stays on your Mac). Run with `ngrok http --url=<your-domain>.ngrok-free.app 3000`. If no free static domain is offered, write that here and fall back to a Cloudflare tunnel (spec §9). | |
| 4 | **Mastodon:** create the team account on `mastodon.social`. Follow ~20 active accounts that post photos and videos, including at least one that uses content warnings. | |
| 5 | **Instagram:** switch the team Instagram account to **Creator** (Settings → Account type and tools). Post at least 1 photo, 1 carousel and 1 video. | |
| 6 | **Meta app:** at developers.facebook.com create an app of type **Business** and add the product "Instagram" → "API setup with Instagram login". Record the **Instagram App ID** and **Instagram App Secret** (not the Meta App ID) in the password manager. Under App roles, add the team Instagram account as an Instagram tester, then accept the invite from Instagram (Settings → Apps and websites → Tester invites). Under Business login settings, add the redirect URI `https://<your-domain>/oauth/instagram/callback`. | |
| 7 | **Backend config:** `cp server/.env.example server/.env` and fill in `IG_APP_ID`, `IG_APP_SECRET`, `PUBLIC_URL=https://<your-domain>`. | |
| 8 | **Probe the real APIs** (tunnel running): `cd server && npm run probe -- mastodon`, then `npm run probe -- instagram`. Log in when the URL is printed. Paste the printed lines into `docs/verification.md` and review `server/test/fixtures/*.json` by eye before committing. | |
