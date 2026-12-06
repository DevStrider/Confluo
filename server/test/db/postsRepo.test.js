import { test } from 'node:test';
import assert from 'node:assert/strict';
import { openDatabase } from '../../src/db/database.js';
import { createSession, getUserIdBySession } from '../../src/db/accountsRepo.js';
import { upsertPosts, queryFeed } from '../../src/db/postsRepo.js';

const post = (id, createdAt, extra = {}) => ({
  platform: 'tumblr',
  platformPostId: id,
  kind: 'photo',
  authorId: 'b1',
  authorName: 'luffy-blog',
  authorAvatarUrl: null,
  title: null,
  text: 'hi',
  postUrl: `https://tumblr.com/p/${id}`,
  createdAt,
  media: [{ type: 'image', url: `https://img/${id}.jpg`, thumbnailUrl: null, width: 500, height: 400 }],
  ...extra,
});

const userId = (db) => getUserIdBySession(db, createSession(db));
const count = (db, table) => db.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get().n;

test('upsert twice keeps one row', () => {
  const db = openDatabase(':memory:');
  const uid = userId(db);
  assert.deepEqual(upsertPosts(db, uid, [post('1', '2026-12-01T00:00:00.000Z')]), { inserted: 1, updated: 0, added: 1 });
  assert.deepEqual(upsertPosts(db, uid, [post('1', '2026-12-01T00:00:00.000Z', { text: 'edited' })]), {
    inserted: 0,
    updated: 1,
    added: 0,
  });
  assert.equal(count(db, 'posts'), 1);
  assert.equal(count(db, 'media'), 1);
  assert.equal(count(db, 'user_posts'), 1);
  assert.equal(queryFeed(db, uid, {})[0].text, 'edited');
});

test('feed is newest first and includes media', () => {
  const db = openDatabase(':memory:');
  const uid = userId(db);
  upsertPosts(db, uid, [post('old', '2026-12-01T10:00:00.000Z'), post('new', '2026-12-03T10:00:00.000Z')]);
  const feed = queryFeed(db, uid, {});
  assert.deepEqual(
    feed.map((p) => p.platformPostId),
    ['new', 'old'],
  );
  assert.deepEqual(feed[0], {
    id: feed[0].id,
    platform: 'tumblr',
    platformPostId: 'new',
    kind: 'photo',
    author: { id: 'b1', name: 'luffy-blog', avatarUrl: null },
    title: null,
    text: 'hi',
    postUrl: 'https://tumblr.com/p/new',
    createdAt: '2026-12-03T10:00:00.000Z',
    media: [{ type: 'image', url: 'https://img/new.jpg', thumbnailUrl: null, width: 500, height: 400 }],
  });
});

test('createdAt is stored as ISO UTC whatever format comes in', () => {
  const db = openDatabase(':memory:');
  const uid = userId(db);
  upsertPosts(db, uid, [post('tz', '2026-12-03T12:00:00+02:00')]);
  assert.equal(queryFeed(db, uid, {})[0].createdAt, '2026-12-03T10:00:00.000Z');
});

test('media keeps its order and is replaced on update', () => {
  const db = openDatabase(':memory:');
  const uid = userId(db);
  const two = [
    { type: 'image', url: 'https://img/a.jpg', thumbnailUrl: null, width: 1, height: 1 },
    { type: 'video', url: 'https://vid/b.mp4', thumbnailUrl: 'https://img/b.jpg', width: 2, height: 2 },
  ];
  upsertPosts(db, uid, [post('m', '2026-12-01T00:00:00.000Z', { media: two })]);
  assert.deepEqual(
    queryFeed(db, uid, {})[0].media.map((m) => m.url),
    ['https://img/a.jpg', 'https://vid/b.mp4'],
  );
  upsertPosts(db, uid, [post('m', '2026-12-01T00:00:00.000Z', { media: [two[1]] })]);
  assert.deepEqual(
    queryFeed(db, uid, {})[0].media.map((m) => m.url),
    ['https://vid/b.mp4'],
  );
  assert.equal(count(db, 'media'), 1);
});

test('before and limit page through the feed', () => {
  const db = openDatabase(':memory:');
  const uid = userId(db);
  upsertPosts(db, uid, [
    post('d1', '2026-12-01T00:00:00.000Z'),
    post('d2', '2026-12-02T00:00:00.000Z'),
    post('d3', '2026-12-03T00:00:00.000Z'),
  ]);
  const page1 = queryFeed(db, uid, { limit: 2 });
  assert.deepEqual(
    page1.map((p) => p.platformPostId),
    ['d3', 'd2'],
  );
  const page2 = queryFeed(db, uid, { limit: 2, before: page1[1].createdAt });
  assert.deepEqual(
    page2.map((p) => p.platformPostId),
    ['d1'],
  );
});

test('feed only shows posts linked to that user', () => {
  const db = openDatabase(':memory:');
  const a = userId(db);
  const b = userId(db);
  upsertPosts(db, a, [post('1', '2026-12-01T00:00:00.000Z')]);
  assert.deepEqual(queryFeed(db, b, {}), []);
});

test('same post fetched by two users is stored once and linked twice', () => {
  const db = openDatabase(':memory:');
  const a = userId(db);
  const b = userId(db);
  upsertPosts(db, a, [post('1', '2026-12-01T00:00:00.000Z')]);
  // Already in the database (updated), but new to b's feed (added).
  assert.deepEqual(upsertPosts(db, b, [post('1', '2026-12-01T00:00:00.000Z')]), { inserted: 0, updated: 1, added: 1 });
  assert.equal(count(db, 'posts'), 1);
  assert.equal(queryFeed(db, b, {}).length, 1);
});

test('a failing post rolls back the whole batch', () => {
  const db = openDatabase(':memory:');
  const uid = userId(db);
  const broken = post('bad', '2026-12-02T00:00:00.000Z', { postUrl: null });
  assert.throws(() => upsertPosts(db, uid, [post('ok', '2026-12-01T00:00:00.000Z'), broken]));
  assert.equal(count(db, 'posts'), 0);
  assert.equal(count(db, 'user_posts'), 0);
});
