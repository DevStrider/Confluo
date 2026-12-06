import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildAuthorizeUrl, exchangeCode, refreshAccessToken } from '../../src/auth/oauth.js';
import { createProviders } from '../../src/auth/providers.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';

const providers = createProviders({
  twitch: { clientId: 'tw-id', clientSecret: 'tw-secret' },
  tumblr: { clientId: 'tb-id', clientSecret: 'tb-secret' },
});
const redirectUri = 'http://localhost:3000/auth/twitch/callback';

test('providers point at the official endpoints with our scopes', () => {
  assert.equal(providers.twitch.authorizeUrl, 'https://id.twitch.tv/oauth2/authorize');
  assert.equal(providers.twitch.tokenUrl, 'https://id.twitch.tv/oauth2/token');
  assert.deepEqual(providers.twitch.scopes, ['user:read:follows']);
  assert.equal(providers.tumblr.authorizeUrl, 'https://www.tumblr.com/oauth2/authorize');
  assert.equal(providers.tumblr.tokenUrl, 'https://api.tumblr.com/v2/oauth2/token');
  assert.deepEqual(providers.tumblr.scopes, ['basic', 'offline_access']);
  assert.equal(providers.tumblr.clientId, 'tb-id');
});

test('authorize url carries client id, redirect, scopes, state', () => {
  const url = new URL(buildAuthorizeUrl(providers.twitch, { redirectUri, state: 's1' }));
  assert.equal(url.origin + url.pathname, 'https://id.twitch.tv/oauth2/authorize');
  assert.equal(url.searchParams.get('client_id'), 'tw-id');
  assert.equal(url.searchParams.get('redirect_uri'), redirectUri);
  assert.equal(url.searchParams.get('scope'), 'user:read:follows');
  assert.equal(url.searchParams.get('state'), 's1');
  assert.equal(url.searchParams.get('response_type'), 'code');
  assert.equal(url.searchParams.get('client_secret'), null);
  assert.equal(new URL(buildAuthorizeUrl(providers.tumblr, { redirectUri, state: 's' })).searchParams.get('scope'),
    'basic offline_access');
});

test('exchangeCode posts form body and computes expiresAt', async () => {
  const f = fakeFetch({
    'https://id.twitch.tv/oauth2/token': { body: { access_token: 'A', refresh_token: 'R', expires_in: 3600 } },
  });
  const tokens = await exchangeCode(providers.twitch, { code: 'c0de', redirectUri, fetchFn: f, now: 1000 });
  assert.deepEqual(tokens, { accessToken: 'A', refreshToken: 'R', expiresAt: 3601000 });
  const { init } = f.calls[0];
  assert.equal(init.method, 'POST');
  assert.equal(init.headers['Content-Type'], 'application/x-www-form-urlencoded');
  const form = new URLSearchParams(init.body);
  assert.equal(form.get('grant_type'), 'authorization_code');
  assert.equal(form.get('code'), 'c0de');
  assert.equal(form.get('client_id'), 'tw-id');
  assert.equal(form.get('client_secret'), 'tw-secret');
  assert.equal(form.get('redirect_uri'), redirectUri);
});

test('missing expires_in gives expiresAt null', async () => {
  const f = fakeFetch({ 'https://api.tumblr.com/v2/oauth2/token': { body: { access_token: 'A' } } });
  const tokens = await exchangeCode(providers.tumblr, { code: 'c', redirectUri, fetchFn: f, now: 1 });
  assert.deepEqual(tokens, { accessToken: 'A', refreshToken: null, expiresAt: null });
});

test('refresh sends refresh_token grant and keeps old refresh token when none returned', async () => {
  const f = fakeFetch({ 'https://api.tumblr.com/v2/oauth2/token': { body: { access_token: 'NEW', expires_in: 60 } } });
  const tokens = await refreshAccessToken(providers.tumblr, { refreshToken: 'OLD', fetchFn: f, now: 0 });
  assert.deepEqual(tokens, { accessToken: 'NEW', refreshToken: 'OLD', expiresAt: 60000 });
  const form = new URLSearchParams(f.calls[0].init.body);
  assert.equal(form.get('grant_type'), 'refresh_token');
  assert.equal(form.get('refresh_token'), 'OLD');
  assert.equal(form.get('client_secret'), 'tb-secret');
});

test('rejected code becomes ApiError for that platform', async () => {
  const f = fakeFetch({
    'https://id.twitch.tv/oauth2/token': { status: 400, body: { status: 400, message: 'Invalid authorization code' } },
  });
  await assert.rejects(
    exchangeCode(providers.twitch, { code: 'bad', redirectUri, fetchFn: f }),
    (e) => e instanceof ApiError && e.platform === 'twitch' && e.status === 400 && /Invalid authorization code/.test(e.message),
  );
});
