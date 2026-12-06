import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createTumblrClient } from '../../src/platforms/tumblr/tumblrClient.js';
import { createTumblrSource } from '../../src/platforms/tumblr/tumblrSource.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';
import { fixture } from '../helpers/fixture.js';

const dashboard = fixture('tumblr/dashboard.json');
const userinfo = fixture('tumblr/userinfo.json');
const posts = dashboard.response.posts;
const API = 'https://api.tumblr.com/v2';
const page = (list) => ({ body: { meta: { status: 200, msg: 'OK' }, response: { posts: list } } });

test('client sends the bearer token and reads response.posts', async () => {
  const f = fakeFetch({ [`${API}/user/dashboard`]: page(posts) });
  const list = await createTumblrClient({ fetchFn: f }).getDashboard('tok', { offset: 20 });
  const url = new URL(f.calls[0].url);
  assert.equal(url.origin + url.pathname, `${API}/user/dashboard`);
  assert.equal(url.searchParams.get('npf'), 'true');
  assert.equal(url.searchParams.get('limit'), '20');
  assert.equal(url.searchParams.get('offset'), '20');
  assert.equal(f.calls[0].init.headers.Authorization, 'Bearer tok');
  assert.equal(list.length, posts.length);
});

test('getProfile uses the user name', async () => {
  const f = fakeFetch({ [`${API}/user/info`]: { body: userinfo } });
  const profile = await createTumblrSource({ fetchFn: f }).getProfile('tok');
  assert.deepEqual(profile, { platformUserId: 'confluo', username: 'confluo' });
});

test('source fetches two pages, maps and dedupes by post id', async () => {
  const f = fakeFetch({
    [`${API}/user/dashboard`]: (url) =>
      new URL(url).searchParams.get('offset') === '0' ? page(posts.slice(0, 3)) : page(posts.slice(2)),
  });
  const result = await createTumblrSource({ fetchFn: f }).fetchLatestPosts('tok', {});
  assert.equal(f.calls.length, 2);
  assert.deepEqual(
    f.calls.map((c) => new URL(c.url).searchParams.get('offset')),
    ['0', '20'],
  );
  assert.deepEqual(
    result.map((p) => p.platformPostId),
    posts.map((p) => p.id_string),
  );
  assert.ok(result.every((p) => p.platform === 'tumblr'));
});

test('source survives page-2 failure', async () => {
  const f = fakeFetch({
    [`${API}/user/dashboard`]: (url) =>
      new URL(url).searchParams.get('offset') === '0' ? page(posts.slice(0, 2)) : { status: 500, body: { meta: { msg: 'Server Error' } } },
  });
  const result = await createTumblrSource({ fetchFn: f }).fetchLatestPosts('tok', {});
  assert.equal(result.length, 2);
});

test('page-1 failure is thrown as a tumblr ApiError', async () => {
  const f = fakeFetch({ [`${API}/user/dashboard`]: { status: 401, body: { meta: { status: 401, msg: 'Unauthorized' } } } });
  await assert.rejects(
    createTumblrSource({ fetchFn: f }).fetchLatestPosts('tok', {}),
    (e) => e instanceof ApiError && e.platform === 'tumblr' && e.status === 401,
  );
});

test('a post that cannot be mapped is skipped, not fatal', async () => {
  const f = fakeFetch({ [`${API}/user/dashboard`]: page([posts[0], { id_string: 'broken' }]) });
  const result = await createTumblrSource({ fetchFn: f }).fetchLatestPosts('tok', {});
  assert.deepEqual(
    result.map((p) => p.platformPostId),
    [posts[0].id_string],
  );
});
