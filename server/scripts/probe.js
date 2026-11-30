// Real-API probe (Phase 2, Task 7). Logs in to ONE platform through the real
// OAuth flow, fetches the profile and one page of posts, prints measurements,
// answers the open "verify in Phase 2" questions, and writes ANONYMISED
// fixtures to test/fixtures/. Raw responses stay in memory; tokens are never printed.
//
// Usage (backend tunnel must forward PUBLIC_URL → localhost:PORT):
//   npm run probe -- mastodon
//   npm run probe -- instagram
import dotenv from 'dotenv';
import express from 'express';
import { writeFileSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadConfig } from '../src/config.js';
import { redact } from '../src/logging.js';
import { httpRequest } from '../src/platforms/http.js';
import { randomToken, pkcePair } from '../src/security/tokens.js';
import * as ig from '../src/auth/instagram-oauth.js';
import * as masto from '../src/auth/mastodon-oauth.js';
import { anonymizeFixture } from './anonymize-fixture.js';

const fixturesDir = join(dirname(fileURLToPath(import.meta.url)), '..', 'test', 'fixtures');
const report = (label, data) => console.log(`${label}: ${JSON.stringify(redact(data))}`);
const measure = (r) => ({ endpoint: r.endpoint, status: r.status, latencyMs: r.latencyMs, bytes: r.bytes, attempts: r.attempts });
const rateHeaders = (r) => Object.fromEntries([...r.headers].filter(([k]) => /ratelimit|usage/i.test(k)));

function saveFixture(name, body, platform) {
  mkdirSync(fixturesDir, { recursive: true });
  const path = join(fixturesDir, `${name}.json`);
  writeFileSync(path, `${JSON.stringify(anonymizeFixture(body, platform), null, 2)}\n`);
  console.log(`wrote ${path}`);
}

async function probeInstagram(config, code, redirectUri) {
  const { shortToken } = await ig.exchangeCode({ appId: config.igAppId, appSecret: config.igAppSecret, redirectUri, code: ig.cleanCode(code) });
  report('instagram short-lived token', { ok: true });
  const { accessToken, expiresAt } = await ig.exchangeLongLived({ appSecret: config.igAppSecret, shortToken });
  report('instagram long-lived token', { expiresAt });

  const me = new URL(`${ig.IG_GRAPH}/me`);
  me.search = new URLSearchParams({ fields: 'user_id,username,name,account_type,profile_picture_url', access_token: accessToken }).toString();
  const profile = await httpRequest({ url: me.toString(), retries: 1 });
  report('instagram profile', { ...measure(profile), accountType: profile.body?.account_type });
  saveFixture('instagram-profile', profile.body, 'instagram');

  const media = new URL(`${ig.IG_GRAPH}/me/media`);
  media.search = new URLSearchParams({
    fields: 'id,caption,media_type,media_url,thumbnail_url,permalink,timestamp,username,children{media_type,media_url,thumbnail_url}',
    limit: '5',
    access_token: accessToken,
  }).toString();
  const page = await httpRequest({ url: media.toString(), retries: 1 });
  const items = page.body?.data ?? [];
  const carousels = items.filter((m) => m.media_type === 'CAROUSEL_ALBUM');
  report('instagram media', {
    ...measure(page),
    count: items.length,
    limitHonoured: items.length <= 5,
    childrenExpanded: carousels.length === 0 ? 'no carousel in first page' : carousels.every((c) => Array.isArray(c.children?.data)),
    videosWithoutMediaUrl: items.filter((m) => m.media_type === 'VIDEO' && !m.media_url).length,
    headers: rateHeaders(page),
  });
  saveFixture('instagram-media', page.body, 'instagram');

  const bad = new URL(`${ig.IG_GRAPH}/me`);
  bad.search = new URLSearchParams({ fields: 'user_id', access_token: `${accessToken.slice(0, 10)}INVALID` }).toString();
  const invalid = await httpRequest({ url: bad.toString() });
  report('instagram invalid token', { status: invalid.status, graphErrorNumber: invalid.body?.error?.code, errorType: invalid.body?.error?.type });
  saveFixture('instagram-invalid-token', invalid.body, 'instagram');
}

async function probeMastodon(config, code, redirectUri, session) {
  const { accessToken, scope } = await masto.exchangeCode({
    instance: config.mastodonInstance, clientId: session.clientId, clientSecret: session.clientSecret, redirectUri, code, codeVerifier: session.verifier,
  });
  report('mastodon token', { grantedScope: scope });
  const auth = { authorization: `Bearer ${accessToken}` };

  const profile = await httpRequest({ url: `${config.mastodonInstance}/api/v1/accounts/verify_credentials`, headers: auth, retries: 1 });
  report('mastodon profile', measure(profile));
  saveFixture('mastodon-profile', profile.body, 'mastodon');

  const home = await httpRequest({ url: `${config.mastodonInstance}/api/v1/timelines/home?limit=40`, headers: auth, retries: 1 });
  const statuses = Array.isArray(home.body) ? home.body : [];
  report('mastodon home', {
    ...measure(home),
    count: statuses.length,
    boosts: statuses.filter((s) => s.reblog).length,
    withContentWarning: statuses.filter((s) => (s.reblog ?? s).spoiler_text).length,
    mediaTypes: [...new Set(statuses.flatMap((s) => (s.reblog ?? s).media_attachments.map((m) => m.type)))],
    linkHeader: home.headers.get('link') ? 'present' : 'absent',
    headers: rateHeaders(home),
  });
  saveFixture('mastodon-home', home.body, 'mastodon');

  const invalid = await httpRequest({ url: `${config.mastodonInstance}/api/v1/timelines/home?limit=1`, headers: { authorization: 'Bearer invalid-token' } });
  report('mastodon invalid token', { status: invalid.status, body: invalid.body });
  saveFixture('mastodon-invalid-token', invalid.body, 'mastodon');

  await masto.revokeToken({ instance: config.mastodonInstance, clientId: session.clientId, clientSecret: session.clientSecret, token: accessToken });
  report('mastodon probe token revoked', { ok: true });
}

async function main() {
  const platform = process.argv[2];
  if (!['instagram', 'mastodon'].includes(platform)) {
    console.error('Usage: npm run probe -- instagram|mastodon');
    process.exit(2);
  }
  dotenv.config({ quiet: true });
  const config = loadConfig();
  const redirectUri = `${config.publicUrl}/oauth/${platform}/callback`;
  const state = randomToken();
  const session = {};
  let authorizeUrl;

  if (platform === 'mastodon') {
    report('mastodon server metadata', await masto.fetchServerMetadata({ instance: config.mastodonInstance }));
    Object.assign(session, await masto.registerApp({ instance: config.mastodonInstance, redirectUri }));
    const { verifier, challenge } = pkcePair();
    session.verifier = verifier;
    authorizeUrl = masto.authorizeUrl({ instance: config.mastodonInstance, clientId: session.clientId, redirectUri, state, codeChallenge: challenge });
  } else {
    authorizeUrl = ig.authorizeUrl({ appId: config.igAppId, redirectUri, state });
  }

  const app = express();
  const server = app.listen(config.port, () => {
    console.log(`\nOpen this URL in a browser and log in with the team ${platform} account:\n\n${authorizeUrl}\n`);
  });
  app.get(`/oauth/${platform}/callback`, async (req, res) => {
    if (req.query.error) {
      res.send('Login was cancelled. You can close this tab.');
      console.error(`Platform returned error=${req.query.error}`);
      server.close();
      return;
    }
    if (req.query.state !== state || !req.query.code) {
      res.status(400).send('Invalid state.');
      return;
    }
    res.send('Probe received the login. You can close this tab and watch the terminal.');
    try {
      if (platform === 'instagram') await probeInstagram(config, String(req.query.code), redirectUri);
      else await probeMastodon(config, String(req.query.code), redirectUri, session);
      console.log('\nProbe finished. Review test/fixtures/*.json by eye before committing.');
    } catch (err) {
      console.error(`Probe failed: ${JSON.stringify(redact({ code: err.code, status: err.status, endpoint: err.endpoint, message: err.message }))}`);
      process.exitCode = 1;
    } finally {
      server.close();
    }
  });
}

main().catch((err) => {
  console.error(`Probe could not start: ${err.message}`);
  process.exit(1);
});
