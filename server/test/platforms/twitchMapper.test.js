import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mapVideo, mapClip } from '../../src/platforms/twitch/twitchMapper.js';
import { fixture } from '../helpers/fixture.js';

const videos = fixture('twitch/videos.json');
const clips = fixture('twitch/clips.json');

test('mapVideo builds embed url, sized thumbnail, prefixed id', () => {
  const v = videos.data[0];
  const p = mapVideo(v, 'https://avatar');
  assert.equal(p.platform, 'twitch');
  assert.equal(p.platformPostId, `vod:${v.id}`);
  assert.match(p.platformPostId, /^vod:\d+$/);
  assert.equal(p.kind, 'vod');
  assert.equal(p.authorId, v.user_id);
  assert.equal(p.authorName, v.user_name);
  assert.equal(p.authorAvatarUrl, 'https://avatar');
  assert.equal(p.title, v.title);
  assert.equal(p.postUrl, v.url);
  assert.equal(p.createdAt, new Date(v.created_at).toISOString());
  assert.equal(p.media.length, 1);
  assert.equal(p.media[0].type, 'embed');
  assert.equal(p.media[0].url, `https://player.twitch.tv/?video=v${v.id}`);
  assert.match(p.media[0].url, /^https:\/\/player\.twitch\.tv\/\?video=v\d+$/);
  assert.doesNotMatch(p.media[0].thumbnailUrl ?? '', /%\{/);
  assert.match(p.media[0].thumbnailUrl, /640x360\.jpg$/);
  assert.equal(p.media[0].width, 640);
  assert.equal(p.media[0].height, 360);
});

test('mapVideo: empty description gives null text, a real one is kept', () => {
  assert.equal(mapVideo({ ...videos.data[0], description: '' }, null).text, null);
  assert.equal(mapVideo({ ...videos.data[0], description: 'gg' }, null).text, 'gg');
});

test('mapVideo: a stream that is still live shows the live preview', () => {
  const preview = `https://static-cdn.jtvnw.net/previews-ttv/live_user_${videos.data[0].user_login}-640x360.jpg`;
  // Twitch sends one of these until the stream has ended.
  for (const thumbnail_url of ['', 'https://vod-secure.twitch.tv/_404/404_processing_%{width}x%{height}.png']) {
    const p = mapVideo({ ...videos.data[0], thumbnail_url }, null);
    assert.equal(p.media[0].thumbnailUrl, preview);
    assert.equal(p.authorAvatarUrl, null);
  }
});

test('mapClip uses broadcaster as author and clip: prefix', () => {
  const c = clips.data[0];
  const p = mapClip(c, 'https://avatar');
  assert.equal(p.platform, 'twitch');
  assert.equal(p.platformPostId, `clip:${c.id}`);
  assert.equal(p.kind, 'clip');
  assert.equal(p.authorId, c.broadcaster_id);
  assert.equal(p.authorName, c.broadcaster_name);
  assert.equal(p.title, c.title);
  assert.equal(p.text, `Clipped by ${c.creator_name}`);
  assert.equal(p.postUrl, c.url);
  assert.equal(p.createdAt, new Date(c.created_at).toISOString());
  assert.deepEqual(p.media, [{ type: 'embed', url: c.embed_url, thumbnailUrl: c.thumbnail_url, width: 480, height: 272 }]);
});
