import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mapTumblrPost } from '../../src/platforms/tumblr/tumblrMapper.js';
import { fixture } from '../helpers/fixture.js';

const posts = fixture('tumblr/dashboard.json').response.posts;
const byId = (id) => posts.find((p) => p.id_string === id);
const photo = byId('834994301447684096'); // nasa: 1 image + text
const hostedVideo = byId('834726497019379712'); // nasa: 2 images + Tumblr-hosted video
const externalVideo = byId('828110959105245184'); // nasa: YouTube video
const reblog = byId('832577330595643392'); // staff: empty content, text in the trail
const reblogImages = byId('818408523445731328'); // staff: empty content, images in the trail

const blocksOf = (p, type) => [...(p.trail ?? []).flatMap((t) => t.content), ...p.content].filter((b) => b.type === type);

test('post fields map from the NPF post', () => {
  const p = mapTumblrPost(photo);
  assert.equal(p.platform, 'tumblr');
  assert.equal(p.platformPostId, '834994301447684096');
  assert.equal(p.authorId, photo.blog.uuid);
  assert.equal(p.authorName, 'nasa');
  assert.equal(p.authorAvatarUrl, 'https://api.tumblr.com/v2/blog/nasa/avatar/64');
  assert.equal(p.postUrl, photo.post_url);
  assert.equal(p.title, null);
});

test('photo post maps first (largest) image', () => {
  const p = mapTumblrPost(photo);
  const [block] = blocksOf(photo, 'image');
  assert.equal(p.kind, 'photo');
  assert.deepEqual(p.media, [
    { type: 'image', url: block.media[0].url, thumbnailUrl: null, width: block.media[0].width, height: block.media[0].height },
  ]);
});

test('text joins every text block with blank lines', () => {
  const p = mapTumblrPost(photo);
  const texts = blocksOf(photo, 'text').map((b) => b.text);
  assert.equal(p.text, texts.join('\n\n'));
});

test('tumblr-hosted video becomes type video with poster, kept in block order', () => {
  const p = mapTumblrPost(hostedVideo);
  const [video] = blocksOf(hostedVideo, 'video');
  assert.equal(p.kind, 'video');
  assert.deepEqual(
    p.media.map((m) => m.type),
    ['image', 'image', 'video'],
  );
  assert.deepEqual(p.media[2], {
    type: 'video',
    url: video.media.url,
    thumbnailUrl: video.poster[0].url,
    width: video.media.width,
    height: video.media.height,
  });
});

test('external video becomes type embed', () => {
  const p = mapTumblrPost(externalVideo);
  const [video] = blocksOf(externalVideo, 'video');
  assert.equal(p.kind, 'video');
  assert.deepEqual(p.media, [
    { type: 'embed', url: video.url, thumbnailUrl: video.poster?.[0]?.url ?? null, width: null, height: null },
  ]);
  assert.match(p.media[0].url, /youtube\.com/);
});

test('reblog takes text from trail', () => {
  const p = mapTumblrPost(reblog);
  assert.ok(p.text && p.text.length > 0);
  assert.equal(p.kind, 'text');
  assert.deepEqual(p.media, []);
});

test('reblog takes images from trail', () => {
  const p = mapTumblrPost(reblogImages);
  assert.equal(p.kind, 'photo');
  assert.equal(p.media.length, blocksOf(reblogImages, 'image').length);
});

test('trail blocks come before the post\'s own blocks', () => {
  const p = mapTumblrPost({
    ...photo,
    trail: [{ content: [{ type: 'text', text: 'original' }] }],
    content: [{ type: 'text', text: 'my comment' }],
  });
  assert.equal(p.text, 'original\n\nmy comment');
});

test('timestamp seconds → ISO string', () => {
  assert.equal(mapTumblrPost({ ...photo, timestamp: 1765000000 }).createdAt, new Date(1765000000000).toISOString());
});

test('no text, no media → null text, kind text; blog without uuid falls back to name', () => {
  const p = mapTumblrPost({ ...photo, blog: { name: 'nasa' }, trail: [], content: [{ type: 'poll' }] });
  assert.equal(p.text, null);
  assert.equal(p.kind, 'text');
  assert.deepEqual(p.media, []);
  assert.equal(p.authorId, 'nasa');
});

test('a post without its link is rejected (the database requires it)', () => {
  assert.throws(() => mapTumblrPost({ ...photo, post_url: undefined }), /Unusable Tumblr post/);
});

test('link, audio and poll blocks give text so the card is not empty', () => {
  const only = (block) => mapTumblrPost({ ...photo, trail: [], content: [block] });

  const link = only({ type: 'link', url: 'https://example.com/a', title: 'Ship log', description: 'Day 3 at sea' });
  assert.equal(link.text, 'Ship log\nDay 3 at sea\nhttps://example.com/a');
  assert.equal(link.kind, 'text');

  const audio = only({ type: 'audio', url: 'https://example.com/song', title: 'Binks', artist: 'Brook' });
  assert.equal(audio.text, '♪ Binks by Brook');

  const poll = only({ type: 'poll', question: 'Best ramen?', answers: [{ answer_text: 'Miso' }, { answer_text: 'Shio' }] });
  assert.equal(poll.text, 'Poll: Best ramen?\n• Miso\n• Shio');
});

test('own text wins over link text', () => {
  const p = mapTumblrPost({
    ...photo,
    trail: [],
    content: [{ type: 'text', text: 'Look at this' }, { type: 'link', url: 'https://example.com', title: 'x' }],
  });
  assert.equal(p.text, 'Look at this');
});
