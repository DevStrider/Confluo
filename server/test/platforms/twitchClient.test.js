import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createTwitchClient } from '../../src/platforms/twitch/twitchClient.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';
import { fixture } from '../helpers/fixture.js';

const users = fixture('twitch/users.json');
const followed = fixture('twitch/followed.json');
const videos = fixture('twitch/videos.json');
const clips = fixture('twitch/clips.json');
const HELIX = 'https://api.twitch.tv/helix';

test('client sends Client-Id and Bearer headers', async () => {
  const f = fakeFetch({ [`${HELIX}/users`]: { body: users } });
  await createTwitchClient({ clientId: 'cid', fetchFn: f }).getMe('tok');
  assert.equal(f.calls[0].init.headers['Client-Id'], 'cid');
  assert.equal(f.calls[0].init.headers.Authorization, 'Bearer tok');
});

test('getMe returns the token owner', async () => {
  const f = fakeFetch({ [`${HELIX}/users`]: { body: { data: [users.data[1]] } } });
  const me = await createTwitchClient({ clientId: 'cid', fetchFn: f }).getMe('tok');
  assert.equal(f.calls[0].url, `${HELIX}/users`);
  assert.deepEqual(me, {
    id: users.data[1].id,
    login: users.data[1].login,
    displayName: users.data[1].display_name,
    profileImageUrl: users.data[1].profile_image_url,
  });
});

test('getUsers asks for every id and maps them by id', async () => {
  const f = fakeFetch({ [`${HELIX}/users`]: { body: users } });
  const ids = users.data.map((u) => u.id);
  const map = await createTwitchClient({ clientId: 'cid', fetchFn: f }).getUsers('tok', ids);
  assert.deepEqual(new URL(f.calls[0].url).searchParams.getAll('id'), ids);
  assert.equal(map.size, 3);
  assert.deepEqual(map.get(users.data[0].id), {
    displayName: users.data[0].display_name,
    profileImageUrl: users.data[0].profile_image_url,
  });
});

test('getUsers with no ids makes no request', async () => {
  const f = fakeFetch({});
  const map = await createTwitchClient({ clientId: 'cid', fetchFn: f }).getUsers('tok', []);
  assert.equal(map.size, 0);
  assert.equal(f.calls.length, 0);
});

test('getFollowedChannels maps broadcaster fields', async () => {
  const f = fakeFetch({ [`${HELIX}/channels/followed`]: { body: followed } });
  const list = await createTwitchClient({ clientId: 'cid', fetchFn: f }).getFollowedChannels('tok', '99');
  const q = new URL(f.calls[0].url).searchParams;
  assert.equal(q.get('user_id'), '99');
  assert.equal(q.get('first'), '20');
  assert.deepEqual(list[0], { broadcasterId: '37402112', broadcasterName: 'shroud' });
  assert.equal(list.length, 3);
});

test('getVideos asks for the latest videos of every type', async () => {
  const f = fakeFetch({ [`${HELIX}/videos`]: { body: videos } });
  const list = await createTwitchClient({ clientId: 'cid', fetchFn: f }).getVideos('tok', '37402112');
  const q = new URL(f.calls[0].url).searchParams;
  assert.equal(q.get('user_id'), '37402112');
  assert.equal(q.get('first'), '5');
  assert.equal(q.get('sort'), 'time');
  assert.equal(q.get('type'), 'all');
  assert.deepEqual(list, videos.data);
});

test('getClips keeps the newest clips, although Twitch sorts them by views', async () => {
  const f = fakeFetch({ [`${HELIX}/clips`]: { body: clips } });
  const since = '2026-11-29T00:00:00.000Z';
  const list = await createTwitchClient({ clientId: 'cid', fetchFn: f }).getClips('tok', '37402112', since, 2);
  const q = new URL(f.calls[0].url).searchParams;
  assert.equal(q.get('broadcaster_id'), '37402112');
  assert.equal(q.get('started_at'), since);
  assert.equal(q.get('first'), '100');
  const newest = clips.data.map((c) => c.created_at).sort().reverse().slice(0, 2);
  assert.deepEqual(list.map((c) => c.created_at), newest);
});

test('an expired token surfaces as a twitch ApiError 401', async () => {
  const f = fakeFetch({
    [`${HELIX}/users`]: { status: 401, body: { error: 'Unauthorized', status: 401, message: 'Invalid OAuth token' } },
  });
  await assert.rejects(
    createTwitchClient({ clientId: 'cid', fetchFn: f }).getMe('old'),
    (e) => e instanceof ApiError && e.platform === 'twitch' && e.status === 401,
  );
});
