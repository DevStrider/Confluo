import { test } from 'node:test';
import assert from 'node:assert/strict';
import { refreshFeed } from '../../src/services/refreshService.js';
import { createProviders } from '../../src/auth/providers.js';
import { openDatabase } from '../../src/db/database.js';
import { createSession, getUserIdBySession, saveAccount } from '../../src/db/accountsRepo.js';
import { queryFeed } from '../../src/db/postsRepo.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';

const providers = createProviders({
  twitch: { clientId: 'id', clientSecret: 'secret' },
  tumblr: { clientId: 'id', clientSecret: 'secret' },
});
const TWITCH_TOKEN = 'https://id.twitch.tv/oauth2/token';

const post = (platform, id) => ({
  platform, platformPostId: id, kind: 'text', authorId: 'a', authorName: 'a', authorAvatarUrl: null,
  title: null, text: 't', postUrl: `https://x/${id}`, createdAt: '2026-12-01T00:00:00.000Z', media: [],
});
const gives = (platform, ...ids) => ({ platform, fetchLatestPosts: async () => ids.map((id) => post(platform, id)) });
const fails = (platform, err) => ({ platform, fetchLatestPosts: async () => { throw err; } });

function newUser(db, platforms = ['twitch', 'tumblr'], overrides = {}) {
  const uid = getUserIdBySession(db, createSession(db));
  for (const platform of platforms) {
    saveAccount(db, uid, {
      platform, platformUserId: '1', username: 'u', accessToken: 'OLD', refreshToken: null, expiresAt: null, ...overrides,
    });
  }
  return uid;
}
const refresh = (db, userId, sources, fetchFn = fakeFetch({})) => refreshFeed({ db, userId, sources, providers, fetchFn });

test('saves posts from both platforms and sums the counts', async () => {
  const db = openDatabase(':memory:');
  const uid = newUser(db);
  const r = await refresh(db, uid, { twitch: gives('twitch', '1', '2'), tumblr: gives('tumblr', '1') });
  assert.deepEqual(r, { inserted: 3, updated: 0, added: 3, errors: [] });
  assert.equal(queryFeed(db, uid).length, 3);
});

test('one source failing keeps the other', async () => {
  const db = openDatabase(':memory:');
  const uid = newUser(db);
  const r = await refresh(db, uid, {
    twitch: gives('twitch', '1', '2'),
    tumblr: fails('tumblr', new ApiError('tumblr', 500, 'boom')),
  });
  assert.deepEqual(r, {
    inserted: 2, updated: 0, added: 2,
    errors: [{ platform: 'tumblr', code: 'failed', message: 'Tumblr could not be refreshed: boom' }],
  });
  assert.equal(queryFeed(db, uid).length, 2);
});

test('second refresh reports updated not inserted', async () => {
  const db = openDatabase(':memory:');
  const uid = newUser(db, ['twitch']);
  const sources = { twitch: gives('twitch', '1', '2') };
  await refresh(db, uid, sources);
  assert.deepEqual(await refresh(db, uid, sources), { inserted: 0, updated: 2, added: 0, errors: [] });
});

test('posts another user already stored still count as added for this user', async () => {
  const db = openDatabase(':memory:');
  const sources = { twitch: gives('twitch', '1', '2') };
  await refresh(db, newUser(db, ['twitch']), sources);
  assert.deepEqual(await refresh(db, newUser(db, ['twitch']), sources), { inserted: 0, updated: 2, added: 2, errors: [] });
});

test('401 and 403 map to reconnect code', async () => {
  for (const status of [401, 403]) {
    const db = openDatabase(':memory:');
    const r = await refresh(db, newUser(db, ['twitch']), { twitch: fails('twitch', new ApiError('twitch', status, 'no')) });
    assert.deepEqual(r.errors, [{ platform: 'twitch', code: 'reconnect', message: 'Twitch login expired. Please reconnect.' }]);
  }
});

test('status 0 maps to connection message', async () => {
  const db = openDatabase(':memory:');
  const r = await refresh(db, newUser(db, ['tumblr']), { tumblr: fails('tumblr', new ApiError('tumblr', 0, 'x')) });
  assert.deepEqual(r.errors, [
    { platform: 'tumblr', code: 'network', message: 'Could not reach Tumblr. Check your connection.' },
  ]);
});

test('expired token is refreshed before fetching', async () => {
  const db = openDatabase(':memory:');
  const uid = newUser(db, ['twitch'], { refreshToken: 'R', expiresAt: Date.now() - 1 });
  const used = [];
  const twitch = { platform: 'twitch', fetchLatestPosts: async (token) => { used.push(token); return []; } };
  const f = fakeFetch({ [TWITCH_TOKEN]: { body: { access_token: 'NEW', expires_in: 3600 } } });
  assert.deepEqual((await refresh(db, uid, { twitch }, f)).errors, []);
  assert.deepEqual(used, ['NEW']);
});

test('a 401 on a token that looked valid is refreshed and retried once', async () => {
  const db = openDatabase(':memory:');
  const uid = newUser(db, ['twitch'], { refreshToken: 'R' });
  const used = [];
  const twitch = {
    platform: 'twitch',
    fetchLatestPosts: async (token) => {
      used.push(token);
      if (token === 'OLD') throw new ApiError('twitch', 401, 'Invalid OAuth token');
      return [post('twitch', '1')];
    },
  };
  const f = fakeFetch({ [TWITCH_TOKEN]: { body: { access_token: 'NEW', expires_in: 3600 } } });
  const r = await refresh(db, uid, { twitch }, f);
  assert.deepEqual(used, ['OLD', 'NEW']);
  assert.deepEqual(r, { inserted: 1, updated: 0, added: 1, errors: [] });
});

test('a 401 that persists after the retry asks to reconnect, without looping', async () => {
  const db = openDatabase(':memory:');
  const uid = newUser(db, ['twitch'], { refreshToken: 'R' });
  let calls = 0;
  const twitch = { platform: 'twitch', fetchLatestPosts: async () => { calls++; throw new ApiError('twitch', 401, 'no'); } };
  const f = fakeFetch({ [TWITCH_TOKEN]: { body: { access_token: 'NEW', expires_in: 3600 } } });
  const r = await refresh(db, uid, { twitch }, f);
  assert.equal(calls, 2);
  assert.equal(r.errors[0].code, 'reconnect');
});
