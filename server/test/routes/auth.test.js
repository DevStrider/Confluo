import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { getAccounts } from '../../src/db/accountsRepo.js';
import { queryFeed } from '../../src/db/postsRepo.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { makePost, stubSource, testApp, TWITCH_TOKEN } from '../helpers/testApp.js';

const start = async (t, platform = 'twitch') =>
  new URL((await request(t.app).get(`/auth/${platform}/start?session=${t.token}`)).headers.location);
const stateFor = async (t, platform) => (await start(t, platform)).searchParams.get('state');

/** Every callback must end in the app, or the login sheet would hang. */
async function callback(t, path) {
  const res = await request(t.app).get(path);
  assert.equal(res.status, 302, path);
  const url = new URL(res.headers.location);
  assert.equal(url.protocol + url.host, 'confluo:auth');
  return Object.fromEntries(url.searchParams);
}

test('auth start redirects to twitch with state and callback url', async () => {
  const loc = await start(await testApp());
  assert.equal(loc.origin + loc.pathname, 'https://id.twitch.tv/oauth2/authorize');
  assert.equal(loc.searchParams.get('redirect_uri'), 'http://localhost:3000/auth/twitch/callback');
  assert.ok(loc.searchParams.get('state'));
});

test('auth start: bad session → 401, unknown platform → 404', async () => {
  const t = await testApp();
  assert.equal((await request(t.app).get('/auth/twitch/start?session=nope')).status, 401);
  assert.equal((await request(t.app).get('/auth/twitch/start')).status, 401);
  for (const p of ['instagram', 'constructor', '__proto__']) {
    assert.equal((await request(t.app).get(`/auth/${p}/start?session=${t.token}`)).status, 404, p);
  }
});

test('callback with valid state saves account and redirects to app ok', async () => {
  for (const platform of ['twitch', 'tumblr']) {
    const t = await testApp();
    const state = await stateFor(t, platform);
    assert.deepEqual(await callback(t, `/auth/${platform}/callback?code=c&state=${state}`), { platform, status: 'ok' });
    const form = new URLSearchParams(t.fetchFn.calls[0].init.body);
    assert.equal(form.get('redirect_uri'), `http://localhost:3000/auth/${platform}/callback`);
    const [account] = getAccounts(t.db, t.userId);
    assert.equal(account.username, `${platform}-user`);
    assert.equal(account.accessToken, 'ACCESS');
    assert.equal(account.refreshToken, 'REFRESH');
  }
});

test('unknown, reused, missing, repeated or wrong-platform state redirects to app with error', async () => {
  const t = await testApp();
  const used = await stateFor(t);
  await callback(t, `/auth/twitch/callback?code=c&state=${used}`);
  t.db.exec('DELETE FROM accounts');
  const tumblrState = await stateFor(t, 'tumblr');
  for (const q of ['code=c&state=nope', `code=c&state=${used}`, 'code=c', 'code=c&state=a&state=b', `code=c&state=${tumblrState}`]) {
    const r = await callback(t, `/auth/twitch/callback?${q}`);
    assert.equal(r.status, 'error', q);
    assert.equal(r.message, 'This login link expired. Please try again.');
  }
  assert.deepEqual(getAccounts(t.db, t.userId), []);
});

test('cancelling on the platform page says so', async () => {
  const t = await testApp();
  const r = await callback(t, `/auth/twitch/callback?error=access_denied&error_description=The+user+denied&state=${await stateFor(t)}`);
  assert.deepEqual(r, { platform: 'twitch', status: 'error', message: 'Login was cancelled.' });
});

test('another platform error is passed on; a missing code is an error', async () => {
  const t = await testApp();
  const r = await callback(t, `/auth/twitch/callback?error=server_error&error_description=Try+later&state=${await stateFor(t)}`);
  assert.equal(r.message, 'Twitch login failed: Try later');
  assert.equal((await callback(t, `/auth/twitch/callback?state=${await stateFor(t)}`)).status, 'error');
});

test('rejected code or failing profile → error and nothing saved', async () => {
  const rejected = await testApp({ routes: { [TWITCH_TOKEN]: { status: 400, body: { message: 'Invalid code' } } } });
  const r = await callback(rejected, `/auth/twitch/callback?code=bad&state=${await stateFor(rejected)}`);
  assert.equal(r.message, 'Twitch login failed: Invalid code');
  assert.deepEqual(getAccounts(rejected.db, rejected.userId), []);

  const getProfile = async () => { throw new ApiError('twitch', 0, 'Could not reach twitch'); };
  const offline = await testApp({ sources: { twitch: { ...stubSource('twitch'), getProfile } } });
  assert.equal((await callback(offline, `/auth/twitch/callback?code=c&state=${await stateFor(offline)}`)).status, 'error');
  assert.deepEqual(getAccounts(offline.db, offline.userId), []);
});

test('logging in again keeps the posts; switching to another account drops the old ones', async () => {
  const t = await testApp({ sources: { twitch: stubSource('twitch', [makePost('twitch', '1')]) } });
  const login = async () => callback(t, `/auth/twitch/callback?code=c&state=${await stateFor(t)}`);
  await login();
  await t.call('post', '/api/feed/refresh');
  await login();
  assert.equal(queryFeed(t.db, t.userId).length, 1);
  t.sources.twitch.getProfile = async () => ({ platformUserId: '99', username: 'someone-else' });
  await login();
  assert.equal(queryFeed(t.db, t.userId).length, 0);
  assert.deepEqual((await t.call('get', '/api/me')).body, { accounts: [{ platform: 'twitch', username: 'someone-else' }] });
});
