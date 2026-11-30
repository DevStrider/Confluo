// Connecting a platform account (spec §8.3).
//   1. POST /api/connect/:platform/start   (app, with session) → authorize_url
//   2. GET  /oauth/:platform/callback      (platform redirect)  → confluo://connect/done?handoff=…
//   3. POST /api/connect/complete          (app, with session, handoff in body) → account
// The platform token never leaves the server, and nothing secret is put in a URL:
// the handoff code is single-use, valid 2 minutes and bound to the session that started the flow.
import express from 'express';
import { ApiError } from '../errors.js';
import { transaction } from '../db/db.js';
import { pkcePair, randomToken, sha256 } from '../security/tokens.js';
import * as instagramOauth from './instagram-oauth.js';
import * as mastodonOauth from './mastodon-oauth.js';

export const PLATFORMS = ['instagram', 'mastodon'];
const STATE_TTL_MS = 10 * 60_000;
const HANDOFF_TTL_MS = 2 * 60_000;
const DONE_URL = 'confluo://connect/done';
const defaultOauth = { instagram: instagramOauth, mastodon: mastodonOauth };

const iso = (ms) => new Date(ms).toISOString();
const redirectUriFor = (config, platform) => `${config.publicUrl}/oauth/${platform}/callback`;

function assertPlatform(platform) {
  if (!PLATFORMS.includes(platform)) throw new ApiError(404, 'unknown_platform', 'Unknown platform.');
}

/** The shape the app sees (docs/API.md "Account"); never includes the token. */
export function toAccountJson(row) {
  return {
    platform: row.platform,
    handle: row.handle,
    display_name: row.display_name ?? null,
    avatar_url: row.avatar_url ?? null,
    status: row.status,
    last_synced_at: row.last_synced_at ?? null,
    token_expires_at: row.token_expires_at ?? null,
  };
}

/** Mastodon client credentials for this (instance, redirect URI), registering once if needed. */
export async function getMastodonApp(db, oauth, { instance, redirectUri, now }) {
  const cached = db.prepare('SELECT client_id, client_secret FROM mastodon_apps WHERE instance = :instance AND redirect_uri = :redirectUri')
    .get({ instance, redirectUri });
  if (cached) return { clientId: cached.client_id, clientSecret: cached.client_secret };
  const app = await oauth.mastodon.registerApp({ instance, redirectUri });
  db.prepare(
    'INSERT OR REPLACE INTO mastodon_apps (instance, redirect_uri, client_id, client_secret, scopes, created_at)'
    + ' VALUES (:instance, :redirectUri, :clientId, :clientSecret, :scopes, :now)',
  ).run({ instance, redirectUri, clientId: app.clientId, clientSecret: app.clientSecret, scopes: mastodonOauth.MASTODON_SCOPES, now: now.toISOString() });
  return app;
}

/** Exchanges the code and looks up the profile. Returns what pending_connections stores. */
async function exchangeForAccount(platform, code, { db, config, oauth, clock, stateRow }) {
  const redirectUri = redirectUriFor(config, platform);
  const now = clock.now();
  if (platform === 'instagram') {
    const { shortToken } = await oauth.instagram.exchangeCode({
      appId: config.igAppId, appSecret: config.igAppSecret, redirectUri, code: oauth.instagram.cleanCode(code),
    });
    const { accessToken, expiresAt } = await oauth.instagram.exchangeLongLived({ appSecret: config.igAppSecret, shortToken, now });
    const profile = await oauth.instagram.fetchProfile({ accessToken });
    return { ...profile, accessToken, tokenExpiresAt: expiresAt.toISOString() };
  }
  const app = await getMastodonApp(db, oauth, { instance: config.mastodonInstance, redirectUri, now });
  const { accessToken } = await oauth.mastodon.exchangeCode({
    instance: config.mastodonInstance, clientId: app.clientId, clientSecret: app.clientSecret, redirectUri, code, codeVerifier: stateRow.code_verifier,
  });
  const profile = await oauth.mastodon.fetchProfile({ instance: config.mastodonInstance, accessToken });
  return { ...profile, accessToken, tokenExpiresAt: null };
}

/** Marks the state used and returns its row, or null if unknown/used/expired/wrong platform. */
function consumeState(db, { state, platform, now }) {
  return transaction(db, () => {
    const row = db.prepare('SELECT * FROM oauth_states WHERE state = :state AND platform = :platform AND used_at IS NULL AND expires_at > :now')
      .get({ state, platform, now: now.toISOString() });
    if (row) db.prepare('UPDATE oauth_states SET used_at = :now WHERE state = :state').run({ now: now.toISOString(), state });
    return row ?? null;
  });
}

/** Routes under /api (session already required by the caller). */
export function mountConnectRoutes(router, deps) {
  const { db, config, clock, logger } = deps;
  const oauth = deps.oauth ?? defaultOauth;

  router.post('/connect/:platform/start', async (req, res) => {
    const { platform } = req.params;
    assertPlatform(platform);
    const now = clock.now();
    const redirectUri = redirectUriFor(config, platform);
    const state = randomToken(32);
    let authorizeUrl;
    let codeVerifier = null;
    if (platform === 'mastodon') {
      const app = await getMastodonApp(db, oauth, { instance: config.mastodonInstance, redirectUri, now });
      const pkce = pkcePair();
      codeVerifier = pkce.verifier;
      authorizeUrl = oauth.mastodon.authorizeUrl({ instance: config.mastodonInstance, clientId: app.clientId, redirectUri, state, codeChallenge: pkce.challenge });
    } else {
      authorizeUrl = oauth.instagram.authorizeUrl({ appId: config.igAppId, redirectUri, state });
    }
    db.prepare(
      'INSERT INTO oauth_states (state, platform, session_id, code_verifier, expires_at, created_at)'
      + ' VALUES (:state, :platform, :sessionId, :codeVerifier, :expires, :now)',
    ).run({ state, platform, sessionId: req.session.id, codeVerifier, expires: iso(now.getTime() + STATE_TTL_MS), now: now.toISOString() });
    logger.info('connect started', { platform });
    res.json({ authorize_url: authorizeUrl });
  });

  router.post('/connect/complete', (req, res) => {
    const handoff = typeof req.body?.handoff === 'string' ? req.body.handoff : '';
    const now = clock.now();
    const result = transaction(db, () => {
      const pending = db.prepare(
        'SELECT * FROM pending_connections WHERE handoff_hash = :hash AND session_id = :sessionId'
        + ' AND used_at IS NULL AND expires_at > :now',
      ).get({ hash: sha256(handoff), sessionId: req.session.id, now: now.toISOString() });
      if (!pending) throw new ApiError(400, 'invalid_handoff', 'That login has expired. Please try connecting again.');
      db.prepare('UPDATE pending_connections SET used_at = :now WHERE id = :id').run({ now: now.toISOString(), id: pending.id });
      return promoteToAccount(db, pending, { config, now });
    });
    logger.info('account connected', { platform: result.account.platform, replaced: result.replaced_previous });
    res.json(result);
  });

  router.get('/accounts', (req, res) => {
    const rows = db.prepare('SELECT * FROM accounts ORDER BY platform').all();
    res.json({ accounts: rows.map(toAccountJson) });
  });

  router.delete('/accounts/:platform', async (req, res) => {
    const { platform } = req.params;
    assertPlatform(platform);
    const account = db.prepare('SELECT * FROM accounts WHERE platform = :platform').get({ platform });
    if (!account) throw new ApiError(404, 'not_connected', 'That account is not connected.');
    if (platform === 'mastodon') {
      const app = db.prepare('SELECT client_id, client_secret FROM mastodon_apps WHERE instance = :instance AND redirect_uri = :redirectUri')
        .get({ instance: account.instance ?? config.mastodonInstance, redirectUri: redirectUriFor(config, platform) });
      if (app) {
        await oauth.mastodon.revokeToken({
          instance: account.instance ?? config.mastodonInstance, clientId: app.client_id, clientSecret: app.client_secret, token: account.access_token, logger,
        });
      }
    }
    // Cascades to posts and media. Deleting by id means a newer account that replaced
    // this one during the revoke above is never removed by mistake.
    db.prepare('DELETE FROM accounts WHERE id = :id').run({ id: account.id });
    logger.info('account disconnected', { platform });
    res.status(204).end();
  });
}

/** Inside the complete transaction: same user → update in place; different user → replace (cascade). */
function promoteToAccount(db, pending, { config, now }) {
  const nowIso = now.toISOString();
  const existing = db.prepare('SELECT id, platform_user_id FROM accounts WHERE platform = :platform').get({ platform: pending.platform });
  const replaced = Boolean(existing && existing.platform_user_id !== pending.platform_user_id);
  const fields = {
    platform: pending.platform,
    platformUserId: pending.platform_user_id,
    handle: pending.handle,
    displayName: pending.display_name,
    avatarUrl: pending.avatar_url,
    instance: pending.platform === 'mastodon' ? config.mastodonInstance : null,
    accessToken: pending.access_token,
    issuedAt: pending.token_issued_at,
    expiresAt: pending.token_expires_at,
    now: nowIso,
  };
  if (existing && !replaced) {
    db.prepare(
      'UPDATE accounts SET handle = :handle, display_name = :displayName, avatar_url = :avatarUrl, instance = :instance,'
      + " access_token = :accessToken, token_issued_at = :issuedAt, token_expires_at = :expiresAt, status = 'ok', updated_at = :now"
      + ' WHERE platform = :platform AND platform_user_id = :platformUserId',
    ).run(fields);
  } else {
    if (replaced) db.prepare('DELETE FROM accounts WHERE id = :id').run({ id: existing.id });
    db.prepare(
      'INSERT INTO accounts (platform, platform_user_id, handle, display_name, avatar_url, instance, access_token,'
      + ' token_issued_at, token_expires_at, connected_at, updated_at)'
      + ' VALUES (:platform, :platformUserId, :handle, :displayName, :avatarUrl, :instance, :accessToken, :issuedAt, :expiresAt, :now, :now)',
    ).run(fields);
  }
  const row = db.prepare('SELECT * FROM accounts WHERE platform = :platform').get({ platform: pending.platform });
  return { account: toAccountJson(row), replaced_previous: replaced };
}

/** GET /oauth/:platform/callback — called by the platform inside the login sheet, no session. */
export function oauthCallbackRouter(deps) {
  const { db, clock, logger } = deps;
  const oauth = deps.oauth ?? defaultOauth;
  const router = express.Router();
  const done = (res, query) => res.redirect(302, `${DONE_URL}?${query}`);

  router.get('/:platform/callback', async (req, res) => {
    const { platform } = req.params;
    if (!PLATFORMS.includes(platform)) return done(res, 'error=failed');
    const state = typeof req.query.state === 'string' ? req.query.state : '';
    const now = clock.now();
    const stateRow = consumeState(db, { state, platform, now });

    if (req.query.error) {
      logger.info('connect cancelled on platform', { platform });
      return done(res, 'error=cancelled');
    }
    if (!stateRow) return done(res, 'error=expired');
    if (typeof req.query.code !== 'string' || !req.query.code) return done(res, 'error=failed');

    try {
      const account = await exchangeForAccount(platform, req.query.code, { ...deps, oauth, stateRow });
      const handoff = randomToken(32);
      db.prepare(
        'INSERT INTO pending_connections (handoff_hash, session_id, platform, platform_user_id, handle, display_name, avatar_url,'
        + ' access_token, token_expires_at, token_issued_at, expires_at, created_at)'
        + ' VALUES (:hash, :sessionId, :platform, :platformUserId, :handle, :displayName, :avatarUrl, :accessToken, :tokenExpiresAt, :now, :expires, :now)',
      ).run({
        hash: sha256(handoff), sessionId: stateRow.session_id, platform,
        platformUserId: account.platformUserId, handle: account.handle, displayName: account.displayName, avatarUrl: account.avatarUrl,
        accessToken: account.accessToken, tokenExpiresAt: account.tokenExpiresAt, now: clock.now().toISOString(),
        expires: iso(clock.now().getTime() + HANDOFF_TTL_MS),
      });
      return done(res, `handoff=${handoff}`);
    } catch (err) {
      logger.warn('connect callback failed', { platform, reason: err.code ?? err.name, httpStatus: err.status, endpoint: err.endpoint });
      return done(res, 'error=failed');
    }
  });
  return router;
}
