import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createTwitchSource } from '../../src/platforms/twitch/twitchSource.js';
import { ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';
import { fixture } from '../helpers/fixture.js';

const users = fixture('twitch/users.json');
const followed = fixture('twitch/followed.json'); // shroud, pokimane, twitchdev
const videos = fixture('twitch/videos.json');
const clips = fixture('twitch/clips.json');
const HELIX = 'https://api.twitch.tv/helix';
const NOW = new Date('2026-12-06T12:00:00.000Z');
const account = { platformUserId: '99', username: 'zoro' };

// Two videos and one clip per channel, re-labelled with that channel's id.
const videosFor = (id) =>
  videos.data.slice(0, 2).map((v, i) => ({ ...v, id: `${id}${i}`, user_id: id, user_name: `user${id}` }));
const clipsFor = (id) => [{ ...clips.data[0], id: `clip-${id}`, broadcaster_id: id, broadcaster_name: `user${id}` }];

function helix({ failVideosFor = [], failClipsFor = [], usersStatus = 200 } = {}) {
  return fakeFetch({
    [`${HELIX}/channels/followed`]: { body: followed },
    [`${HELIX}/videos`]: (url) => {
      const id = new URL(url).searchParams.get('user_id');
      return failVideosFor.includes(id) ? { status: 500, body: { message: 'boom' } } : { body: { data: videosFor(id) } };
    },
    [`${HELIX}/clips`]: (url) => {
      const id = new URL(url).searchParams.get('broadcaster_id');
      return failClipsFor.includes(id) ? { status: 500, body: { message: 'boom' } } : { body: { data: clipsFor(id) } };
    },
    [`${HELIX}/users`]: usersStatus === 200 ? { body: users } : { status: usersStatus, body: { message: 'nope' } },
  });
}

const source = (f) => createTwitchSource({ clientId: 'cid', fetchFn: f, now: () => NOW });
const ids = followed.data.map((c) => c.broadcaster_id);

test('returns vods and clips from followed channels with avatars', async () => {
  const f = helix();
  const posts = await source(f).fetchLatestPosts('tok', account);

  assert.equal(new URL(f.calls[0].url).searchParams.get('user_id'), '99');
  assert.equal(posts.length, ids.length * 3);
  assert.equal(posts.filter((p) => p.kind === 'vod').length, ids.length * 2);
  assert.equal(posts.filter((p) => p.kind === 'clip').length, ids.length);
  assert.ok(posts.every((p) => p.platform === 'twitch'));

  const shroudAvatar = users.data.find((u) => u.id === '37402112').profile_image_url;
  assert.ok(posts.filter((p) => p.authorId === '37402112').every((p) => p.authorAvatarUrl === shroudAvatar));

  const clipCall = f.calls.find((c) => c.url.startsWith(`${HELIX}/clips`));
  assert.equal(new URL(clipCall.url).searchParams.get('started_at'), '2026-11-29T12:00:00.000Z');
  const usersCall = f.calls.find((c) => c.url.startsWith(`${HELIX}/users`));
  assert.deepEqual(new URL(usersCall.url).searchParams.getAll('id').sort(), [...ids].sort());
});

test('one channel failing still returns the others', async () => {
  const posts = await source(helix({ failVideosFor: ['44445592'], failClipsFor: ['44445592'] })).fetchLatestPosts(
    'tok',
    account,
  );
  assert.equal(posts.length, (ids.length - 1) * 3);
  assert.ok(posts.every((p) => p.authorId !== '44445592'));
});

test('a failed clips call keeps that channel\'s videos', async () => {
  const posts = await source(helix({ failClipsFor: ['37402112'] })).fetchLatestPosts('tok', account);
  assert.equal(posts.filter((p) => p.authorId === '37402112').map((p) => p.kind).join(), 'vod,vod');
});

test('all channel calls failing throws ApiError', async () => {
  await assert.rejects(
    source(helix({ failVideosFor: ids, failClipsFor: ids })).fetchLatestPosts('tok', account),
    (e) => e instanceof ApiError && e.platform === 'twitch' && e.status === 500,
  );
});

test('followed-channels failure (e.g. expired token) is thrown', async () => {
  const f = fakeFetch({ [`${HELIX}/channels/followed`]: { status: 401, body: { message: 'Invalid OAuth token' } } });
  await assert.rejects(source(f).fetchLatestPosts('tok', account), (e) => e instanceof ApiError && e.status === 401);
});

test('following nobody gives an empty list without more calls', async () => {
  const f = fakeFetch({ [`${HELIX}/channels/followed`]: { body: { total: 0, data: [], pagination: {} } } });
  assert.deepEqual(await source(f).fetchLatestPosts('tok', account), []);
  assert.equal(f.calls.length, 1);
});

test('avatars failing to load leave posts without avatars', async () => {
  const posts = await source(helix({ usersStatus: 500 })).fetchLatestPosts('tok', account);
  assert.equal(posts.length, ids.length * 3);
  assert.ok(posts.every((p) => p.authorAvatarUrl === null));
});

test('getProfile maps login and id', async () => {
  const f = fakeFetch({ [`${HELIX}/users`]: { body: { data: [users.data[1]] } } });
  assert.deepEqual(await source(f).getProfile('tok'), {
    platformUserId: users.data[1].id,
    username: users.data[1].login,
  });
});
