import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  MASTODON_SCOPES, registerApp, authorizeUrl, exchangeCode, fetchProfile, revokeToken, fetchServerMetadata,
} from '../src/auth/mastodon-oauth.js';
import { stubServer, sendJson } from './support/stub-server.js';
import { captureLogger } from './helpers.js';

test('scopes are the minimal read:statuses profile', () => {
  assert.equal(MASTODON_SCOPES, 'read:statuses profile');
});

test('authorizeUrl carries code flow, scopes, PKCE S256, state and exact redirect_uri', () => {
  const url = new URL(authorizeUrl({
    instance: 'https://mastodon.social', clientId: 'cid', redirectUri: 'https://x.example.invalid/oauth/mastodon/callback',
    state: 'st', codeChallenge: 'ch',
  }));
  assert.equal(url.origin + url.pathname, 'https://mastodon.social/oauth/authorize');
  const p = url.searchParams;
  assert.equal(p.get('response_type'), 'code');
  assert.equal(p.get('client_id'), 'cid');
  assert.equal(p.get('scope'), 'read:statuses profile');
  assert.equal(p.get('code_challenge'), 'ch');
  assert.equal(p.get('code_challenge_method'), 'S256');
  assert.equal(p.get('state'), 'st');
  assert.equal(p.get('redirect_uri'), 'https://x.example.invalid/oauth/mastodon/callback');
});

test('registerApp posts client_name, redirect_uris and scopes', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { client_id: 'cid', client_secret: 'csec', client_secret_expires_at: 0 }));
  try {
    const app = await registerApp({ instance: s.url, redirectUri: 'https://x.example.invalid/cb' });
    assert.deepEqual(app, { clientId: 'cid', clientSecret: 'csec' });
    const req = s.seen[0];
    assert.equal(req.method, 'POST');
    assert.equal(req.url.pathname, '/api/v1/apps');
    assert.deepEqual(JSON.parse(req.body), {
      client_name: 'Confluo', redirect_uris: ['https://x.example.invalid/cb'], scopes: 'read:statuses profile',
    });
  } finally { await s.close(); }
});

test('exchangeCode posts code_verifier and client_secret', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { access_token: 'tok', token_type: 'Bearer', scope: 'read:statuses profile', created_at: 1 }));
  try {
    const out = await exchangeCode({
      instance: s.url, clientId: 'cid', clientSecret: 'csec', redirectUri: 'https://x.example.invalid/cb', code: 'c0de', codeVerifier: 'ver',
    });
    assert.deepEqual(out, { accessToken: 'tok', scope: 'read:statuses profile' });
    const form = new URLSearchParams(s.seen[0].body);
    assert.equal(s.seen[0].url.pathname, '/oauth/token');
    assert.equal(form.get('grant_type'), 'authorization_code');
    assert.equal(form.get('code'), 'c0de');
    assert.equal(form.get('client_id'), 'cid');
    assert.equal(form.get('client_secret'), 'csec');
    assert.equal(form.get('redirect_uri'), 'https://x.example.invalid/cb');
    assert.equal(form.get('code_verifier'), 'ver');
  } finally { await s.close(); }
});

test('exchangeCode is never retried', async () => {
  const s = await stubServer((req, res) => sendJson(res, 503, {}));
  try {
    await assert.rejects(exchangeCode({ instance: s.url, clientId: 'a', clientSecret: 'b', redirectUri: 'https://c', code: 'd', codeVerifier: 'e' }),
      (err) => err.code === 'upstream_error');
    assert.equal(s.hits(), 1);
  } finally { await s.close(); }
});

test('exchangeCode rejected code → auth_expired', async () => {
  const s = await stubServer((req, res) => sendJson(res, 400, { error: 'invalid_grant', error_description: 'bad' }));
  try {
    await assert.rejects(exchangeCode({ instance: s.url, clientId: 'a', clientSecret: 'b', redirectUri: 'https://c', code: 'd', codeVerifier: 'e' }),
      (err) => err.code === 'auth_expired' && err.status === 400);
  } finally { await s.close(); }
});

test('registerApp and revokeToken are never retried', async () => {
  const s = await stubServer((req, res) => sendJson(res, 503, {}));
  const { logger } = captureLogger();
  try {
    await assert.rejects(registerApp({ instance: s.url, redirectUri: 'https://x' }));
    await revokeToken({ instance: s.url, clientId: 'a', clientSecret: 'b', token: 't', logger }); // swallows
    assert.equal(s.hits(), 2);
  } finally { await s.close(); }
});

test('revokeToken posts client credentials and token as form', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, {}));
  try {
    await revokeToken({ instance: s.url, clientId: 'cid', clientSecret: 'csec', token: 'tok' });
    const form = new URLSearchParams(s.seen[0].body);
    assert.equal(s.seen[0].url.pathname, '/oauth/revoke');
    assert.deepEqual(Object.fromEntries(form), { client_id: 'cid', client_secret: 'csec', token: 'tok' });
  } finally { await s.close(); }
});

test('fetchProfile maps acct to @acct@host and sends bearer', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, {
    id: '109', username: 'confluo', acct: 'confluo', display_name: 'Confluo Team', avatar_static: 'https://m/a.png', avatar: 'https://m/a.gif',
  }));
  try {
    const p = await fetchProfile({ instance: s.url, accessToken: 'tok' });
    assert.deepEqual(p, { platformUserId: '109', handle: `@confluo@${s.host.split(':')[0]}`, displayName: 'Confluo Team', avatarUrl: 'https://m/a.png' });
    assert.equal(s.seen[0].url.pathname, '/api/v1/accounts/verify_credentials');
    assert.equal(s.seen[0].headers.authorization, 'Bearer tok');
  } finally { await s.close(); }
});

test('fetchProfile retries once on 503', async () => {
  const s = await stubServer((req, res, n) => (n === 1 ? sendJson(res, 503, {}) : sendJson(res, 200, { id: '1', acct: 'a', display_name: '', avatar_static: null })));
  try {
    const p = await fetchProfile({ instance: s.url, accessToken: 'tok', retryDelayMs: 5 });
    assert.equal(p.platformUserId, '1');
    assert.equal(p.displayName, null);
    assert.equal(s.hits(), 2);
  } finally { await s.close(); }
});

test('fetchProfile 401 → auth_expired', async () => {
  const s = await stubServer((req, res) => sendJson(res, 401, { error: 'The access token is invalid' }));
  try {
    await assert.rejects(fetchProfile({ instance: s.url, accessToken: 'bad' }), (err) => err.code === 'auth_expired');
  } finally { await s.close(); }
});

test('fetchServerMetadata reports PKCE S256 support and scopes', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, {
    code_challenge_methods_supported: ['S256'], scopes_supported: ['read', 'read:statuses', 'profile'],
  }));
  try {
    assert.deepEqual(await fetchServerMetadata({ instance: s.url }), { pkceS256: true, supportsProfileScope: true });
    assert.equal(s.seen[0].url.pathname, '/.well-known/oauth-authorization-server');
  } finally { await s.close(); }
});

test('fetchProfile builds the handle from username and the contacted host, ignoring acct domains', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { id: '7', username: 'confluo', acct: 'admin@other.example', display_name: 'X' }));
  try {
    const p = await fetchProfile({ instance: s.url, accessToken: 'tok' });
    assert.equal(p.handle, '@confluo@127.0.0.1');
  } finally { await s.close(); }
});
