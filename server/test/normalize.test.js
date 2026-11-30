// Tests for the Instagram and Mastodon normalisers and their fetchLatest clients.
// Normalisers run against the hand-made edge fixtures (and the real anonymised
// fixtures once the probe has captured them); fetchLatest runs against a local stub.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as instagram from '../src/platforms/instagram.js';
import * as mastodon from '../src/platforms/mastodon.js';
import { UpstreamError } from '../src/platforms/errors.js';
import { stubServer, sendJson } from './support/stub-server.js';

const { normalizeInstagramMedia } = instagram;
const { normalizeMastodonStatus } = mastodon;

const fixturesDir = join(dirname(fileURLToPath(import.meta.url)), 'fixtures');
const load = (name) => JSON.parse(readFileSync(join(fixturesDir, name), 'utf8'));
const realIgPath = join(fixturesDir, 'instagram-media.json');
const realMastoPath = join(fixturesDir, 'mastodon-home.json');

const igPage = load('edge/instagram-media.json');
const home = load('edge/mastodon-home.json');
const HOST = 'social.example.invalid';
const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;
const TOKEN = 'test-token-must-never-leak-0123456789';

const profile = { platformUserId: '1784000000000001', handle: 'user_1', displayName: 'User 1', avatarUrl: 'https://media.example.invalid/avatar/ig.png' };
const igItem = (id) => igPage.data.find((m) => m.id === id);
const mastoStatus = (id) => home.find((s) => s.id === id);
const masto = (id) => normalizeMastodonStatus(mastoStatus(id), { instanceHost: HOST });

// ---------- Instagram normaliser ----------

test('instagram: every edge item normalises with createdAt ending in .000Z', () => {
  for (const item of igPage.data) {
    const post = normalizeInstagramMedia(item, profile);
    assert.ok(post, `item ${item.id} normalised`);
    assert.match(post.createdAt, ISO);
    assert.ok(post.createdAt.endsWith('.000Z'));
  }
  assert.equal(normalizeInstagramMedia(igItem('17900000000000001'), profile).createdAt, '2026-11-28T18:04:11.000Z');
});

test('instagram: image normalises to the full NormalizedPost shape', () => {
  assert.deepEqual(normalizeInstagramMedia(igItem('17900000000000001'), profile), {
    platformPostId: '17900000000000001',
    authorId: '1784000000000001',
    authorHandle: 'user_1',
    authorName: 'User 1',
    authorAvatarUrl: 'https://media.example.invalid/avatar/ig.png',
    text: 'Campus at sunset #netw903',
    contentWarning: null,
    sensitive: false,
    boostedBy: null,
    permalink: 'https://instagram.example.invalid/p/FAKE0001/',
    createdAt: '2026-11-28T18:04:11.000Z',
    editedAt: null,
    media: [{ type: 'image', url: 'https://media.example.invalid/image/1.jpg', previewUrl: null, altText: null }],
  });
});

test('instagram: a carousel yields one media item per child, in order', () => {
  const item = igItem('17900000000000002');
  const post = normalizeInstagramMedia(item, profile);
  assert.equal(post.media.length, item.children.data.length);
  assert.deepEqual(post.media, [
    { type: 'image', url: 'https://media.example.invalid/image/2.jpg', previewUrl: null, altText: null },
    { type: 'video', url: 'https://media.example.invalid/video/3.mp4', previewUrl: 'https://media.example.invalid/thumb/3.jpg', altText: null },
    { type: 'image', url: 'https://media.example.invalid/image/4.jpg', previewUrl: null, altText: null },
  ]);
});

test('instagram: video with media_url keeps url and thumbnail', () => {
  assert.deepEqual(normalizeInstagramMedia(igItem('17900000000000003'), profile).media, [
    { type: 'video', url: 'https://media.example.invalid/video/5.mp4', previewUrl: 'https://media.example.invalid/thumb/5.jpg', altText: null },
  ]);
});

test('instagram: video without media_url → url null, previewUrl from thumbnail_url', () => {
  const post = normalizeInstagramMedia(igItem('17900000000000004'), profile);
  assert.equal(post.media[0].url, null);
  assert.equal(post.media[0].previewUrl, 'https://media.example.invalid/thumb/6.jpg');
  assert.equal(post.text, null, 'no caption → text null');
});

test('instagram: missing id or timestamp → null; nullable profile fields become null', () => {
  const item = igItem('17900000000000001');
  assert.equal(normalizeInstagramMedia({ ...item, id: undefined }, profile), null);
  assert.equal(normalizeInstagramMedia({ ...item, timestamp: undefined }, profile), null);
  assert.equal(normalizeInstagramMedia({ ...item, timestamp: 'not a date' }, profile), null);
  assert.equal(normalizeInstagramMedia(null, profile), null);
  const bare = normalizeInstagramMedia(item, { platformUserId: '1', handle: 'u' });
  assert.equal(bare.authorName, null);
  assert.equal(bare.authorAvatarUrl, null);
});

test('instagram: real captured fixture items all normalise', { skip: !existsSync(realIgPath) && 'real fixture not captured yet (Task 7 probe)' }, () => {
  const real = JSON.parse(readFileSync(realIgPath, 'utf8'));
  for (const item of real.data) {
    const post = normalizeInstagramMedia(item, profile);
    assert.ok(post, `item ${item.id} normalised`);
    assert.ok(post.createdAt.endsWith('.000Z'));
    if (item.media_type === 'CAROUSEL_ALBUM' && item.children?.data) assert.equal(post.media.length, item.children.data.length);
  }
});

// ---------- Mastodon normaliser ----------

test('mastodon: plain post normalises to the full NormalizedPost shape', () => {
  assert.deepEqual(masto('113500000000000001'), {
    platformPostId: '113500000000000001',
    authorId: '109000000000000001',
    authorHandle: '@user_1@social.example.invalid',
    authorName: 'User 1',
    authorAvatarUrl: 'https://media.example.invalid/avatar/1-static.png',
    text: 'Hello @user_2 and #netw903\nFish & chips :blobcat:\n\nRead news.example.invalid/articles/…',
    contentWarning: null,
    sensitive: false,
    boostedBy: null,
    permalink: 'https://social.example.invalid/@user_1/113500000000000001',
    createdAt: '2026-11-29T10:00:00.000Z',
    editedAt: '2026-11-29T10:05:30.000Z',
    media: [],
  });
});

test('mastodon: edge home fixture → at most 40 posts, all handles start with @, one skipped', () => {
  const posts = home.map((s) => normalizeMastodonStatus(s, { instanceHost: HOST }));
  const valid = posts.filter(Boolean);
  assert.ok(valid.length <= 40);
  assert.equal(posts.length - valid.length, 1);
  for (const p of valid) {
    assert.ok(p.authorHandle.startsWith('@'), p.authorHandle);
    assert.match(p.createdAt, ISO);
  }
});

test('mastodon: real captured home fixture → at most 40 posts, all handles start with @', { skip: !existsSync(realMastoPath) && 'real fixture not captured yet (Task 7 probe)' }, () => {
  const real = JSON.parse(readFileSync(realMastoPath, 'utf8'));
  const posts = real.map((s) => normalizeMastodonStatus(s, { instanceHost: 'mastodon.social' })).filter(Boolean);
  assert.ok(posts.length <= 40);
  for (const p of posts) assert.ok(p.authorHandle.startsWith('@'));
});

test('mastodon: boost → original id and author, boostedBy is the booster handle', () => {
  const post = masto('113500000000000002');
  assert.equal(post.platformPostId, '113400000000000900');
  assert.equal(post.authorId, '109000000000000003');
  assert.equal(post.authorHandle, '@user_3@remote.example.invalid', 'remote acct keeps its own domain');
  assert.equal(post.boostedBy, '@user_4@social.example.invalid');
  assert.equal(post.text, 'Original post from another server');
  assert.equal(post.permalink, 'https://remote.example.invalid/@user_3/900');
  assert.equal(post.createdAt, '2026-11-28T22:10:00.000Z');
});

test('mastodon: CW → contentWarning is spoiler_text and sensitive is true', () => {
  const post = masto('113500000000000003');
  assert.equal(post.contentWarning, 'Spoilers for the final exam');
  assert.equal(post.sensitive, true);
  assert.equal(post.authorName, null, 'empty display_name → null');
  assert.deepEqual(post.media, [{
    type: 'video',
    url: 'https://media.example.invalid/video/10.mp4',
    previewUrl: 'https://media.example.invalid/preview/10.png',
    altText: 'A whiteboard with the solution written on it',
  }]);
});

test("mastodon: gifv → type 'gif'", () => {
  assert.deepEqual(masto('113500000000000004').media, [
    { type: 'gif', url: 'https://media.example.invalid/gifv/11.mp4', previewUrl: 'https://media.example.invalid/preview/11.png', altText: null },
  ]);
});

test('mastodon: media with url:null is kept with url === null', () => {
  assert.deepEqual(masto('113500000000000005').media, [
    { type: 'image', url: null, previewUrl: 'https://media.example.invalid/preview/12.png', altText: 'Processing photo' },
  ]);
});

test('mastodon: audio and unknown attachments are dropped', () => {
  const { media } = masto('113500000000000006');
  assert.deepEqual(media.map((m) => m.type), ['image']);
  assert.equal(media[0].url, 'https://media.example.invalid/image/15.png');
});

test('mastodon: Arabic + emoji content survives intact', () => {
  assert.equal(masto('113500000000000007').text, 'مرحبا 👋 #جامعة');
});

test('mastodon: missing created_at, id or account → null', () => {
  assert.equal(masto('113500000000000008'), null);
  const ok = mastoStatus('113500000000000001');
  assert.equal(normalizeMastodonStatus({ ...ok, id: undefined }, { instanceHost: HOST }), null);
  assert.equal(normalizeMastodonStatus({ ...ok, account: undefined }, { instanceHost: HOST }), null);
  assert.equal(normalizeMastodonStatus({ ...ok, created_at: 'nope' }, { instanceHost: HOST }), null);
  assert.equal(normalizeMastodonStatus(null, { instanceHost: HOST }), null);
});

test('mastodon: permalink falls back to uri when url is null; empty content → text null', () => {
  const s = { ...mastoStatus('113500000000000001'), url: null, content: '' };
  const post = normalizeMastodonStatus(s, { instanceHost: HOST });
  assert.equal(post.permalink, s.uri);
  assert.equal(post.text, null);
});

// ---------- instagram.fetchLatest ----------

const IG_FIELDS = 'id,caption,media_type,media_url,thumbnail_url,permalink,timestamp,username,children{media_type,media_url,thumbnail_url}';

test('instagram.fetchLatest requests /me/media with the documented fields and limit=25', async () => {
  const page = { ...igPage, data: [...igPage.data, { media_type: 'IMAGE' }] };
  const s = await stubServer((req, res) => sendJson(res, 200, page));
  try {
    const r = await instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url });
    const q = s.seen[0].url;
    assert.equal(q.pathname, '/me/media');
    assert.equal(q.searchParams.get('fields'), IG_FIELDS);
    assert.equal(q.searchParams.get('limit'), '25');
    assert.equal(q.searchParams.get('access_token'), TOKEN);
    assert.equal(r.posts.length, 4);
    assert.equal(r.skipped, 1);
    assert.equal(r.partial, false);
    assert.equal(r.metrics.endpoint, `GET ${s.host}/me/media`);
    assert.equal(r.metrics.status, 200);
    assert.equal(r.metrics.attempts, 1);
    assert.ok(r.metrics.bytes > 0);
    assert.equal(typeof r.metrics.latencyMs, 'number');
    assert.ok(!r.metrics.endpoint.includes(TOKEN));
  } finally { await s.close(); }
});

test('instagram.fetchLatest falls back to /{id}/children for a carousel without children', async () => {
  const carousel = { ...igItem('17900000000000002') };
  delete carousel.children;
  const children = { data: [
    { media_type: 'IMAGE', media_url: 'https://media.example.invalid/image/90.jpg', id: '1' },
    { media_type: 'VIDEO', thumbnail_url: 'https://media.example.invalid/thumb/91.jpg', id: '2' },
  ] };
  const s = await stubServer((req, res) => {
    if (req.url.pathname === '/me/media') return sendJson(res, 200, { data: [carousel, igItem('17900000000000001')] });
    return sendJson(res, 200, children);
  });
  try {
    const r = await instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url });
    assert.equal(s.hits(), 2);
    const fallback = s.seen[1].url;
    assert.equal(fallback.pathname, '/17900000000000002/children');
    assert.equal(fallback.searchParams.get('fields'), 'media_type,media_url,thumbnail_url');
    assert.equal(fallback.searchParams.get('access_token'), TOKEN);
    assert.deepEqual(r.posts[0].media, [
      { type: 'image', url: 'https://media.example.invalid/image/90.jpg', previewUrl: null, altText: null },
      { type: 'video', url: null, previewUrl: 'https://media.example.invalid/thumb/91.jpg', altText: null },
    ]);
    assert.equal(r.posts[1].media.length, 1);
    assert.equal(r.metrics.endpoint, `GET ${s.host}/me/media`, 'metrics describe the main call');
    assert.equal(r.metrics.attempts, 2, 'attempts include the children call');
  } finally { await s.close(); }
});

test('instagram.fetchLatest retries a 503 once', async () => {
  const s = await stubServer((req, res, n) => (n === 1 ? sendJson(res, 503, {}) : sendJson(res, 200, { data: [igItem('17900000000000001')] })));
  try {
    const r = await instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url, retryDelayMs: 5 });
    assert.equal(s.hits(), 2);
    assert.equal(r.posts.length, 1);
    assert.equal(r.metrics.attempts, 2);
  } finally { await s.close(); }
});

test('instagram.fetchLatest forwards the deadline', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, { data: [] }));
  try {
    await assert.rejects(
      instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url, deadline: new Date(Date.now() - 1) }),
      (err) => err instanceof UpstreamError && err.code === 'timeout',
    );
    assert.equal(s.hits(), 0, 'an expired deadline means no request is sent');
  } finally { await s.close(); }
});

test('instagram.fetchLatest maps invalid token (400, code 190) to auth_expired', async () => {
  const body = { error: { message: 'Error validating access token', type: 'OAuthException', code: 190, fbtrace_id: 'fake-trace' } };
  const s = await stubServer((req, res) => sendJson(res, 400, body));
  try {
    await assert.rejects(instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url }), (err) => {
      assert.ok(err instanceof UpstreamError);
      assert.equal(err.code, 'auth_expired');
      assert.equal(err.status, 400);
      assert.equal(err.attempts, 1, 'a 4xx is not retried');
      assert.equal(err.endpoint, `GET ${s.host}/me/media`);
      assert.equal(typeof err.latencyMs, 'number');
      assert.ok(err.bytes > 0);
      assert.ok(!JSON.stringify({ ...err, message: err.message }).includes(TOKEN), 'no token in the error');
      return true;
    });
    assert.equal(s.hits(), 1);
  } finally { await s.close(); }
});

test('instagram.fetchLatest maps rate-limit code 4 to rate_limited and a bad 2xx body to invalid_payload', async () => {
  let reply = { status: 400, body: { error: { message: 'Application request limit reached', type: 'OAuthException', code: 4 } } };
  const s = await stubServer((req, res) => sendJson(res, reply.status, reply.body));
  try {
    await assert.rejects(instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url }), { code: 'rate_limited' });
    reply = { status: 200, body: { data: 'not an array' } };
    await assert.rejects(instagram.fetchLatest({ accessToken: TOKEN, profile, baseUrl: s.url }), { code: 'invalid_payload' });
  } finally { await s.close(); }
});

// ---------- mastodon.fetchLatest ----------

test('mastodon.fetchLatest requests the home timeline with limit=40 and a bearer token', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, home));
  try {
    const r = await mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN });
    const req = s.seen[0];
    assert.equal(req.url.pathname, '/api/v1/timelines/home');
    assert.equal(req.url.searchParams.get('limit'), '40');
    assert.equal(req.headers.authorization, `Bearer ${TOKEN}`);
    assert.equal(r.posts.length, home.length - 1);
    assert.equal(r.skipped, 1);
    assert.equal(r.partial, false);
    assert.equal(r.posts[0].authorHandle, '@user_1@127.0.0.1', 'local accounts get the contacted host');
    assert.equal(r.metrics.endpoint, `GET ${s.host}/api/v1/timelines/home`);
    assert.equal(r.metrics.status, 200);
    assert.equal(r.metrics.attempts, 1);
    assert.ok(r.metrics.bytes > 0);
  } finally { await s.close(); }
});

test('mastodon.fetchLatest maps 401 to auth_expired, 429 to rate_limited with resetAt, 206 to partial:true', async () => {
  let reply;
  const s = await stubServer((req, res) => sendJson(res, reply.status, reply.body, reply.headers));
  try {
    reply = { status: 401, body: { error: 'The access token is invalid' } };
    await assert.rejects(mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN }), (err) => {
      assert.equal(err.code, 'auth_expired');
      assert.equal(err.status, 401);
      assert.equal(err.attempts, 1);
      assert.ok(!JSON.stringify({ ...err, message: err.message }).includes(TOKEN));
      return true;
    });

    reply = { status: 429, body: { error: 'Too many requests' }, headers: { 'x-ratelimit-reset': '2026-11-30T12:05:00.000Z' } };
    await assert.rejects(mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN }), (err) => {
      assert.equal(err.code, 'rate_limited');
      assert.ok(err.resetAt instanceof Date);
      assert.equal(err.resetAt.toISOString(), '2026-11-30T12:05:00.000Z');
      return true;
    });

    reply = { status: 429, body: { error: 'Too many requests' } };
    await assert.rejects(mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN }), (err) => err.code === 'rate_limited' && err.resetAt === undefined);

    reply = { status: 206, body: home.slice(0, 2) };
    const r = await mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN });
    assert.equal(r.partial, true);
    assert.equal(r.posts.length, 2);
    assert.equal(r.metrics.status, 206);
  } finally { await s.close(); }
});

test('mastodon.fetchLatest maps other non-2xx and a non-array body to invalid_payload', async () => {
  let reply;
  const s = await stubServer((req, res) => sendJson(res, reply.status, reply.body));
  try {
    reply = { status: 404, body: { error: 'Record not found' } };
    await assert.rejects(mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN }), { code: 'invalid_payload', status: 404 });
    reply = { status: 200, body: { not: 'an array' } };
    await assert.rejects(mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN }), { code: 'invalid_payload' });
  } finally { await s.close(); }
});

test('mastodon.fetchLatest retries a 503 once', async () => {
  const s = await stubServer((req, res, n) => (n === 1 ? sendJson(res, 503, {}) : sendJson(res, 200, home.slice(0, 1))));
  try {
    const r = await mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN, retryDelayMs: 5 });
    assert.equal(s.hits(), 2);
    assert.equal(r.posts.length, 1);
    assert.equal(r.metrics.attempts, 2);
  } finally { await s.close(); }
});

test('mastodon.fetchLatest forwards the deadline', async () => {
  const s = await stubServer((req, res) => sendJson(res, 200, []));
  try {
    await assert.rejects(
      mastodon.fetchLatest({ instance: s.url, accessToken: TOKEN, deadline: new Date(Date.now() - 1) }),
      (err) => err instanceof UpstreamError && err.code === 'timeout',
    );
    assert.equal(s.hits(), 0);
  } finally { await s.close(); }
});
