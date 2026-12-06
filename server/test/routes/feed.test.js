import { test } from 'node:test';
import assert from 'node:assert/strict';
import { queryFeed } from '../../src/db/postsRepo.js';
import { makePost, stubSource, testApp, TWITCH_TOKEN } from '../helpers/testApp.js';

const days = [1, 3, 2].map((d) => makePost('twitch', `d${d}`, `2026-12-0${d}T00:00:00.000Z`));
const withPosts = async () => {
  const t = await testApp({ sources: { twitch: stubSource('twitch', days) } });
  t.link('twitch');
  return t;
};

test('refresh with no accounts → 400', async () => {
  const res = await (await testApp()).call('post', '/api/feed/refresh');
  assert.equal(res.status, 400);
  assert.deepEqual(res.body, { error: 'Connect at least one account first.' });
});

test('refresh twice does not duplicate', async () => {
  const t = await withPosts();
  assert.deepEqual((await t.call('post', '/api/feed/refresh')).body, { inserted: 3, updated: 0, added: 3, errors: [] });
  assert.deepEqual((await t.call('post', '/api/feed/refresh')).body, { inserted: 0, updated: 3, added: 0, errors: [] });
  assert.equal((await t.call('get', '/api/feed')).body.posts.length, 3);
});

test('feed returns newest first', async () => {
  const t = await withPosts();
  await t.call('post', '/api/feed/refresh');
  const { body } = await t.call('get', '/api/feed');
  assert.deepEqual(body.posts.map((p) => p.platformPostId), ['d3', 'd2', 'd1']);
  assert.equal(body.nextBefore, null);
});

test('bad limit or before → 400', async () => {
  const t = await withPosts();
  for (const q of ['limit=0', 'limit=501', 'limit=2.5', 'limit=abc', 'limit=', 'limit=1&limit=2', 'before=yesterday', 'before=', 'before=2026&before=2025']) {
    const res = await t.call('get', `/api/feed?${q}`);
    assert.equal(res.status, 400, q);
    assert.equal(typeof res.body.error, 'string');
  }
});

test('feed pagination: limit=2 gives nextBefore; before=nextBefore gives the rest', async () => {
  const t = await withPosts();
  await t.call('post', '/api/feed/refresh');
  const first = (await t.call('get', '/api/feed?limit=2')).body;
  assert.equal(first.nextBefore, '2026-12-02T00:00:00.000Z');
  const rest = (await t.call('get', `/api/feed?limit=2&before=${encodeURIComponent(first.nextBefore)}`)).body;
  assert.deepEqual(rest.posts.map((p) => p.platformPostId), ['d1']);
  assert.equal(rest.nextBefore, null);
});

test('two refreshes at once share one run, so a token is renewed only once', async () => {
  const t = await withPosts();
  t.link('twitch', { refreshToken: 'R', expiresAt: 1 });
  let fetches = 0;
  t.sources.twitch.fetchLatestPosts = async () => {
    fetches++;
    await new Promise((resolve) => setTimeout(resolve, 100));
    return days;
  };
  const [a, b] = await Promise.all([t.call('post', '/api/feed/refresh'), t.call('post', '/api/feed/refresh')]);
  assert.deepEqual(a.body, b.body);
  assert.equal(fetches, 1);
  assert.equal(t.fetchFn.calls.filter((c) => c.url === TWITCH_TOKEN).length, 1);
  await t.call('post', '/api/feed/refresh');
  assert.equal(fetches, 2, 'a later refresh runs again');
});

test('disconnecting during a refresh does not bring the posts back', async () => {
  const t = await withPosts();
  t.sources.twitch.fetchLatestPosts = async () => {
    await t.call('delete', '/api/accounts/twitch');
    return days;
  };
  const res = await t.call('post', '/api/feed/refresh');
  assert.deepEqual(res.body, { inserted: 0, updated: 0, added: 0, errors: [] });
  assert.equal(queryFeed(t.db, t.userId).length, 0);
});
