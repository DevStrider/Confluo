import { test } from 'node:test';
import assert from 'node:assert/strict';
import { ensureFreshToken } from '../../src/auth/tokenService.js';
import { createProviders } from '../../src/auth/providers.js';
import { openDatabase } from '../../src/db/database.js';
import { createSession, deleteAccount, getAccounts, getUserIdBySession, saveAccount } from '../../src/db/accountsRepo.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';

const provider = createProviders({
  twitch: { clientId: 'id', clientSecret: 'secret' },
  tumblr: { clientId: 'id', clientSecret: 'secret' },
}).twitch;
const TOKEN_URL = 'https://id.twitch.tv/oauth2/token';
const NOW = 1_000_000_000;

function setup(overrides = {}) {
  const db = openDatabase(':memory:');
  const uid = getUserIdBySession(db, createSession(db));
  saveAccount(db, uid, {
    platform: 'twitch', platformUserId: '42', username: 'zoro',
    accessToken: 'OLD', refreshToken: 'R1', expiresAt: NOW + 3_600_000, ...overrides,
  });
  return { db, account: getAccounts(db, uid)[0], stored: () => getAccounts(db, uid)[0] };
}
const run = ({ db, account }, fetchFn, extra = {}) =>
  ensureFreshToken({ db, account, provider, fetchFn, now: NOW, ...extra });

test('valid token is returned unchanged, no network call', async () => {
  const f = fakeFetch({});
  assert.equal(await run(setup(), f), 'OLD');
  assert.equal(f.calls.length, 0);
});

test('unknown expiry or no refresh token returns the stored token, no network call', async () => {
  const f = fakeFetch({});
  assert.equal(await run(setup({ expiresAt: null }), f), 'OLD');
  assert.equal(await run(setup({ expiresAt: NOW - 1, refreshToken: null }), f), 'OLD');
  assert.equal(f.calls.length, 0);
});

test('a token expiring within a minute is refreshed and both new tokens are saved', async () => {
  const s = setup({ expiresAt: NOW + 60_000 });
  const f = fakeFetch({ [TOKEN_URL]: { body: { access_token: 'NEW', refresh_token: 'R2', expires_in: 100 } } });
  assert.equal(await run(s, f), 'NEW');
  const row = s.stored();
  assert.equal(row.accessToken, 'NEW');
  assert.equal(row.refreshToken, 'R2');
  assert.equal(row.expiresAt, NOW + 100_000);
});

test('force refreshes a token that still looks valid', async () => {
  const f = fakeFetch({ [TOKEN_URL]: { body: { access_token: 'NEW', expires_in: 100 } } });
  assert.equal(await run(setup(), f, { force: true }), 'NEW');
});

test('a rejected refresh token (400) means reconnect: ApiError 401', async () => {
  const f = fakeFetch({ [TOKEN_URL]: { status: 400, body: { message: 'Invalid refresh token' } } });
  await assert.rejects(run(setup({ expiresAt: NOW - 1 }), f),
    (e) => e instanceof ApiError && e.platform === 'twitch' && e.status === 401);
});

test('being offline or rate limited, or a platform outage, is not a login problem', async () => {
  await assert.rejects(run(setup({ expiresAt: NOW - 1 }), fakeFetch({})), (e) => e.status === 0);
  for (const status of [429, 503]) {
    const f = fakeFetch({ [TOKEN_URL]: { status, body: {} } });
    await assert.rejects(run(setup({ expiresAt: NOW - 1 }), f), (e) => e.status === status);
  }
});

test('renewing a token never overwrites an account linked in the meantime', async () => {
  const s = setup({ expiresAt: NOW - 1 });
  const other = getUserIdBySession(s.db, createSession(s.db));
  const f = fakeFetch({
    [TOKEN_URL]: () => {
      // While Twitch answers, zoro disconnects and someone else links an account (SQLite reuses the row id).
      deleteAccount(s.db, 1, 'twitch');
      saveAccount(s.db, other, { platform: 'twitch', platformUserId: '7', username: 'nami', accessToken: 'NAMI', refreshToken: 'NAMI-R' });
      return { body: { access_token: 'ZORO-NEW', refresh_token: 'R2', expires_in: 100 } };
    },
  });
  await run(s, f);
  const [nami] = getAccounts(s.db, other);
  assert.equal(nami.id, s.account.id, 'same row id, or this test proves nothing');
  assert.equal(nami.accessToken, 'NAMI');
});
