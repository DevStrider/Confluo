import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  IG_GRAPH, IG_SCOPES, authorizeUrl, cleanCode, exchangeCode, exchangeLongLived, refreshLongLived, fetchProfile, shouldRefresh,
} from '../src/auth/instagram-oauth.js';
import { classifyInstagramError } from '../src/platforms/instagram-errors.js';
import { stubServer, sendJson } from './support/stub-server.js';

const H = 3600_000;
const D = 24 * H;
const urls = (s) => ({ authorize: s.url, api: s.url, graph: s.url });

test('graph base is versioned v27.0 and scope is instagram_business_basic', () => {
  assert.equal(IG_GRAPH, 'https://graph.instagram.com/v27.0');
  assert.equal(IG_SCOPES, 'instagram_business_basic');
});

test('authorizeUrl uses www.instagram.com/oauth/authorize with code flow, scope and state', () => {
  const url = new URL(authorizeUrl({ appId: '123', redirectUri: 'https://x.example.invalid/oauth/instagram/callback', state: 'st' }));
  assert.equal(url.origin + url.pathname, 'https://www.instagram.com/oauth/authorize');
  assert.deepEqual(Object.fromEntries(url.searchParams), {
    client_id: '123', redirect_uri: 'https://x.example.invalid/oauth/instagram/callback',
    response_type: 'code', scope: 'instagram_business_basic', state: 'st',
  });
});

test("cleanCode strips the trailing '#_'", () => {
  assert.equal(cleanCode('abc#_'), 'abc');
  assert.equal(cleanCode('abc'), 'abc');
});

test('exchangeCode reads data[0].access_token and posts the form', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { data: [{ access_token: 'short', user_id: '1789', permissions: 'instagram_business_basic' }] }));
  try {
    const out = await exchangeCode({ appId: 'aid', appSecret: 'asec', redirectUri: 'https://cb', code: 'c0de', baseUrls: urls(s) });
    assert.deepEqual(out, { shortToken: 'short', userId: '1789' });
    assert.equal(s.seen[0].url.pathname, '/oauth/access_token');
    assert.deepEqual(Object.fromEntries(new URLSearchParams(s.seen[0].body)), {
      client_id: 'aid', client_secret: 'asec', grant_type: 'authorization_code', redirect_uri: 'https://cb', code: 'c0de',
    });
  } finally { await s.close(); }
});

test('exchangeCode also accepts the flat response shape', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { access_token: 'short', user_id: 1789, permissions: ['instagram_business_basic'] }));
  try {
    assert.deepEqual(await exchangeCode({ appId: 'a', appSecret: 'b', redirectUri: 'https://c', code: 'd', baseUrls: urls(s) }), { shortToken: 'short', userId: '1789' });
  } finally { await s.close(); }
});

test('exchangeCode rejected code → auth_expired', async () => {
  const s = await stubServer((req, res) => sendJson(res, 400, { error_type: 'OAuthException', code: 400, error_message: 'Matching code was not found or was already used' }));
  try {
    await assert.rejects(exchangeCode({ appId: 'a', appSecret: 'b', redirectUri: 'https://c', code: 'd', baseUrls: urls(s) }), (e) => e.code === 'auth_expired');
  } finally { await s.close(); }
});

test('exchangeLongLived computes expiresAt = now + expires_in', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { access_token: 'long', token_type: 'bearer', expires_in: 5184000 }));
  try {
    const now = new Date('2026-12-01T00:00:00.000Z');
    const out = await exchangeLongLived({ appSecret: 'asec', shortToken: 'short', now, baseUrls: urls(s) });
    assert.deepEqual(out, { accessToken: 'long', expiresAt: new Date(now.getTime() + 5184000_000) });
    assert.equal(s.seen[0].url.pathname, '/access_token');
    assert.deepEqual(Object.fromEntries(s.seen[0].url.searchParams), { grant_type: 'ig_exchange_token', client_secret: 'asec', access_token: 'short' });
  } finally { await s.close(); }
});

test('refreshLongLived calls refresh_access_token with ig_refresh_token', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { access_token: 'long2', token_type: 'bearer', expires_in: 5184000 }));
  try {
    const now = new Date('2026-12-01T00:00:00.000Z');
    const out = await refreshLongLived({ accessToken: 'long', now, baseUrls: urls(s) });
    assert.equal(out.accessToken, 'long2');
    assert.equal(s.seen[0].url.pathname, '/refresh_access_token');
    assert.deepEqual(Object.fromEntries(s.seen[0].url.searchParams), { grant_type: 'ig_refresh_token', access_token: 'long' });
  } finally { await s.close(); }
});

test('exchangeCode, exchangeLongLived and refreshLongLived are never retried', async () => {
  const s = await stubServer((req, res) => sendJson(res, 503, {}));
  try {
    await assert.rejects(exchangeCode({ appId: 'a', appSecret: 'b', redirectUri: 'https://c', code: 'd', baseUrls: urls(s) }));
    await assert.rejects(exchangeLongLived({ appSecret: 'b', shortToken: 's', baseUrls: urls(s) }));
    await assert.rejects(refreshLongLived({ accessToken: 't', baseUrls: urls(s) }));
    assert.equal(s.hits(), 3);
  } finally { await s.close(); }
});

test('fetchProfile requests the documented fields and maps them', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, {
    id: 'app-scoped', user_id: '1784', username: 'confluo_demo', name: 'Confluo', account_type: 'MEDIA_CREATOR', profile_picture_url: 'https://cdn/p.jpg',
  }));
  try {
    const p = await fetchProfile({ accessToken: 'tok', baseUrls: urls(s) });
    assert.deepEqual(p, { platformUserId: '1784', handle: 'confluo_demo', displayName: 'Confluo', avatarUrl: 'https://cdn/p.jpg' });
    assert.equal(s.seen[0].url.pathname, '/me');
    assert.equal(s.seen[0].url.searchParams.get('fields'), 'user_id,username,name,account_type,profile_picture_url');
    assert.equal(s.seen[0].url.searchParams.get('access_token'), 'tok');
  } finally { await s.close(); }
});

test('fetchProfile retries once on 503', async () => {
  const s = await stubServer((req, res, n) => (n === 1 ? sendJson(res, 503, {}) : sendJson(res, 200, { user_id: '1', username: 'u' })));
  try {
    const p = await fetchProfile({ accessToken: 'tok', baseUrls: urls(s), retryDelayMs: 5 });
    assert.deepEqual(p, { platformUserId: '1', handle: 'u', displayName: null, avatarUrl: null });
    assert.equal(s.hits(), 2);
  } finally { await s.close(); }
});

test('shouldRefresh false when token is 23h old', () => {
  const now = new Date('2026-12-10T00:00:00Z');
  assert.equal(shouldRefresh({ issuedAt: new Date(now - 23 * H), expiresAt: new Date(now.getTime() + 2 * D), now }), false);
});

test('shouldRefresh true at 25h old with 6 days left', () => {
  const now = new Date('2026-12-10T00:00:00Z');
  assert.equal(shouldRefresh({ issuedAt: new Date(now - 25 * H), expiresAt: new Date(now.getTime() + 6 * D), now }), true);
});

test('shouldRefresh false with 30 days left', () => {
  const now = new Date('2026-12-10T00:00:00Z');
  assert.equal(shouldRefresh({ issuedAt: new Date(now - 30 * D), expiresAt: new Date(now.getTime() + 30 * D), now }), false);
});

test('shouldRefresh false once expired (cannot be refreshed)', () => {
  const now = new Date('2026-12-10T00:00:00Z');
  assert.equal(shouldRefresh({ issuedAt: new Date(now - 61 * D), expiresAt: new Date(now - H), now }), false);
});

test('classifyInstagramError maps token and rate-limit errors', () => {
  const r = (status, body) => ({ status, body });
  assert.equal(classifyInstagramError(r(400, { error: { type: 'OAuthException', code: 190, message: 'expired' } })), 'auth_expired');
  assert.equal(classifyInstagramError(r(401, { error: { type: 'OAuthException', code: 102 } })), 'auth_expired');
  assert.equal(classifyInstagramError(r(400, { error_type: 'OAuthException', code: 400, error_message: 'used' })), 'auth_expired');
  for (const code of [4, 17, 32, 613]) assert.equal(classifyInstagramError(r(400, { error: { code } })), 'rate_limited');
  assert.equal(classifyInstagramError(r(429, {})), 'rate_limited');
  assert.equal(classifyInstagramError(r(400, { error: { type: 'GraphMethodException', code: 100 } })), 'invalid_payload');
  assert.equal(classifyInstagramError(r(200, { data: [] })), null);
});
