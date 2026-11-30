// Tests for the feed service (queryFeed, cursors, time zones, authors) and the
// GET /api/feed and GET /api/authors routes. Data is seeded with plain
// parameterised INSERTs into an in-memory database.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { openDb } from '../src/db/db.js';
import { ApiError } from '../src/errors.js';
import { createBaseApp, installErrorHandling } from '../src/index.js';
import { queryFeed, encodeCursor, decodeCursor, zonedDayStartUtc, listAuthors } from '../src/services/feed.js';
import { feedRouter } from '../src/routes/feed-routes.js';
import { startTestServer, fakeClock, captureLogger } from './helpers.js';
import { validate } from './support/contract.js';

const T0 = '2026-12-01T10:00:00.000Z';

// ---- seeding helpers --------------------------------------------------------

function insertAccount(db, platform) {
  return Number(db.prepare(`INSERT INTO accounts (platform, platform_user_id, handle, access_token, token_issued_at, connected_at, updated_at)
    VALUES (:platform, :uid, :handle, 'tok', :t, :t, :t)`).run({ platform, uid: `${platform}-me`, handle: `me_${platform}`, t: T0 }).lastInsertRowid);
}

let postSeq = 0;
function insertPost(db, accountId, platform, createdAt, extra = {}) {
  postSeq += 1;
  const row = {
    account_id: accountId, platform, platform_post_id: `pp${postSeq}`,
    author_id: 'a1', author_handle: 'author_one', author_name: null, author_avatar_url: null,
    content_text: `post ${postSeq}`, content_warning: null, is_sensitive: 0, boosted_by: null,
    permalink: null, created_at: createdAt, edited_at: null, t: T0, ...extra,
  };
  return Number(db.prepare(`INSERT INTO posts (account_id, platform, platform_post_id, author_id, author_handle, author_name,
      author_avatar_url, content_text, content_warning, is_sensitive, boosted_by, permalink, created_at, edited_at,
      first_fetched_at, last_fetched_at)
    VALUES (:account_id, :platform, :platform_post_id, :author_id, :author_handle, :author_name, :author_avatar_url,
      :content_text, :content_warning, :is_sensitive, :boosted_by, :permalink, :created_at, :edited_at, :t, :t)`).run(row).lastInsertRowid);
}

function insertMedia(db, postId, position, type, url, previewUrl = null, altText = null) {
  db.prepare(`INSERT INTO media (post_id, position, type, url, preview_url, alt_text)
    VALUES (:postId, :position, :type, :url, :previewUrl, :altText)`).run({ postId, position, type, url, previewUrl, altText });
}

/** One connected account per platform. */
function seededDb() {
  const db = openDb(':memory:');
  return { db, ig: insertAccount(db, 'instagram'), md: insertAccount(db, 'mastodon') };
}

const ids = (page) => page.posts.map((p) => p.id);

// ---- cursors ---------------------------------------------------------------

test('cursor round-trips and is base64url JSON', () => {
  const s = encodeCursor({ createdAt: '2026-12-02T17:59:00.000Z', id: 1841 });
  assert.match(s, /^[A-Za-z0-9_-]+$/);
  assert.equal(s, 'eyJjIjoiMjAyNi0xMi0wMlQxNzo1OTowMC4wMDBaIiwiaSI6MTg0MX0'); // the API.md example
  assert.deepEqual(decodeCursor(s), { createdAt: '2026-12-02T17:59:00.000Z', id: 1841 });
});

test('decodeCursor rejects garbage with 400 invalid_filter', () => {
  const bad = [
    '', 'not a cursor!', 'abc', Buffer.from('[1,2]').toString('base64url'),
    Buffer.from('{"c":"yesterday","i":1}').toString('base64url'),
    Buffer.from('{"c":"2026-12-02T17:59:00.000Z","i":"1"}').toString('base64url'),
    Buffer.from('{"c":"2026-12-02T17:59:00.000Z","i":-3}').toString('base64url'),
  ];
  for (const s of bad) {
    assert.throws(() => decodeCursor(s), (err) => err instanceof ApiError && err.status === 400
      && err.code === 'invalid_filter' && err.message === 'Invalid feed filter.', `cursor ${JSON.stringify(s)}`);
  }
});

// ---- time zones -------------------------------------------------------------

test('zonedDayStartUtc: UTC midnight is the date itself', () => {
  assert.equal(zonedDayStartUtc('2026-12-04', 'UTC'), '2026-12-04T00:00:00.000Z');
});

test('zonedDayStartUtc: Cairo (UTC+2 in December) starts the day at 22:00Z the day before', () => {
  assert.equal(zonedDayStartUtc('2026-12-04', 'Africa/Cairo'), '2026-12-03T22:00:00.000Z');
});

test('zonedDayStartUtc: America/New_York across the 2026-03-08 and 2026-11-01 DST changes', () => {
  assert.equal(zonedDayStartUtc('2026-03-07', 'America/New_York'), '2026-03-07T05:00:00.000Z'); // EST
  assert.equal(zonedDayStartUtc('2026-03-08', 'America/New_York'), '2026-03-08T05:00:00.000Z'); // still EST at midnight
  assert.equal(zonedDayStartUtc('2026-03-09', 'America/New_York'), '2026-03-09T04:00:00.000Z'); // EDT
  assert.equal(zonedDayStartUtc('2026-11-01', 'America/New_York'), '2026-11-01T04:00:00.000Z'); // still EDT at midnight
  assert.equal(zonedDayStartUtc('2026-11-02', 'America/New_York'), '2026-11-02T05:00:00.000Z'); // EST
});

test('zonedDayStartUtc: a zone whose DST change skips or repeats midnight (America/Santiago)', () => {
  // 2026-09-06: clocks jump from 00:00 (-04) to 01:00 (-03), so the day starts at 01:00 local.
  assert.equal(zonedDayStartUtc('2026-09-06', 'America/Santiago'), '2026-09-06T04:00:00.000Z');
  // 2026-04-05: at 00:00 (-03) clocks fall back to 23:00 (-04); the day starts at the second midnight.
  assert.equal(zonedDayStartUtc('2026-04-05', 'America/Santiago'), '2026-04-05T04:00:00.000Z');
});

// ---- queryFeed ----------------------------------------------------------------

test('posts have exactly the API.md shape, with media in position order', () => {
  const { db, ig, md } = seededDb();
  const igPost = insertPost(db, ig, 'instagram', '2026-12-02T18:04:11.000Z', {
    platform_post_id: '17900000000000001', author_id: '17840000000000001', author_handle: 'confluo_demo',
    author_name: 'Confluo', author_avatar_url: 'https://media.example.invalid/avatar/1.jpg', content_text: 'Sunset at the GUC',
    permalink: 'https://www.instagram.com/p/EXAMPLE/',
  });
  insertMedia(db, igPost, 1, 'video', null, 'https://media.example.invalid/thumb/2.jpg');
  insertMedia(db, igPost, 0, 'image', 'https://media.example.invalid/image/1.jpg');
  const mdPost = insertPost(db, md, 'mastodon', '2026-12-02T17:59:00.000Z', {
    content_text: null, content_warning: 'TV spoilers', is_sensitive: 1, boosted_by: '@confluo@mastodon.social',
    edited_at: '2026-12-02T18:01:30.000Z',
  });

  const page = queryFeed(db, {});
  assert.deepEqual(page.posts[0], {
    id: String(igPost), platform: 'instagram', platform_post_id: '17900000000000001',
    author: { id: '17840000000000001', handle: 'confluo_demo', name: 'Confluo', avatar_url: 'https://media.example.invalid/avatar/1.jpg' },
    text: 'Sunset at the GUC', content_warning: null, sensitive: false, boosted_by: null,
    permalink: 'https://www.instagram.com/p/EXAMPLE/', created_at: '2026-12-02T18:04:11.000Z', edited_at: null,
    media: [
      { type: 'image', url: 'https://media.example.invalid/image/1.jpg', preview_url: null, alt_text: null },
      { type: 'video', url: null, preview_url: 'https://media.example.invalid/thumb/2.jpg', alt_text: null },
    ],
  });
  const second = page.posts[1];
  assert.equal(second.id, String(mdPost));
  assert.equal(second.sensitive, true);
  assert.equal(second.text, null);
  assert.deepEqual(second.media, []);
  assert.equal(page.nextCursor, null);
  for (const post of page.posts) assert.deepEqual(validate('Post', post), []);
});

test('7 posts with identical created_at paged with limit=2 return each exactly once in order', () => {
  const { db, ig } = seededDb();
  const same = '2026-12-02T12:00:00.000Z';
  const inserted = Array.from({ length: 7 }, () => String(insertPost(db, ig, 'instagram', same)));
  const seen = [];
  let cursor;
  let pages = 0;
  do {
    const page = queryFeed(db, { limit: 2, cursor });
    assert.ok(page.posts.length <= 2);
    seen.push(...ids(page));
    cursor = page.nextCursor ?? undefined;
    pages += 1;
  } while (cursor);
  assert.equal(pages, 4);
  assert.deepEqual(seen, [...inserted].reverse()); // equal timestamps: higher id first
});

test('new post inserted between page 1 and 2 does not shift page 2', () => {
  const { db, ig } = seededDb();
  const p = [1, 2, 3, 4, 5].map((h) => String(insertPost(db, ig, 'instagram', `2026-12-02T0${h}:00:00.000Z`)));
  const page1 = queryFeed(db, { limit: 2 });
  assert.deepEqual(ids(page1), [p[4], p[3]]);
  insertPost(db, ig, 'instagram', '2026-12-02T09:00:00.000Z');             // newer than everything
  insertPost(db, ig, 'instagram', '2026-12-02T04:00:00.000Z');             // same time as the cursor, higher id
  const page2 = queryFeed(db, { limit: 2, cursor: page1.nextCursor });
  assert.deepEqual(ids(page2), [p[2], p[1]]);
});

test('last page has a null cursor and limit defaults to 30', () => {
  const { db, ig } = seededDb();
  for (let i = 0; i < 31; i += 1) insertPost(db, ig, 'instagram', `2026-12-02T10:00:${String(i).padStart(2, '0')}.000Z`);
  const first = queryFeed(db, {});
  assert.equal(first.posts.length, 30);
  assert.ok(first.nextCursor);
  const last = queryFeed(db, { cursor: first.nextCursor });
  assert.equal(last.posts.length, 1);
  assert.equal(last.nextCursor, null);
});

test('feed: today filter respects tz', () => {
  const { db, ig } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-03T21:59:00.000Z'); // 23:59 on Dec 3 in Cairo
  const late = String(insertPost(db, ig, 'instagram', '2026-12-03T22:01:00.000Z')); // 00:01 on Dec 4 in Cairo
  insertPost(db, ig, 'instagram', '2026-12-04T22:00:00.000Z'); // 00:00 on Dec 5 in Cairo
  const page = queryFeed(db, { from: '2026-12-04', to: '2026-12-04', tz: 'Africa/Cairo' });
  assert.deepEqual(ids(page), [late]);
});

test('from and to are inclusive whole days in UTC by default', () => {
  const { db, ig } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-02T23:59:59.999Z');
  const a = String(insertPost(db, ig, 'instagram', '2026-12-03T00:00:00.000Z'));
  const b = String(insertPost(db, ig, 'instagram', '2026-12-04T23:59:59.999Z'));
  insertPost(db, ig, 'instagram', '2026-12-05T00:00:00.000Z');
  assert.deepEqual(ids(queryFeed(db, { from: '2026-12-03', to: '2026-12-04' })), [b, a]);
  assert.deepEqual(ids(queryFeed(db, { from: '2026-12-04' })).length, 2);
  assert.deepEqual(ids(queryFeed(db, { to: '2026-12-02' })).length, 1);
});

test('platforms filter', () => {
  const { db, ig, md } = seededDb();
  const i1 = String(insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z'));
  const m1 = String(insertPost(db, md, 'mastodon', '2026-12-02T11:00:00.000Z'));
  assert.deepEqual(ids(queryFeed(db, { platforms: ['instagram'] })), [i1]);
  assert.deepEqual(ids(queryFeed(db, { platforms: ['mastodon'] })), [m1]);
  assert.deepEqual(ids(queryFeed(db, { platforms: ['instagram', 'mastodon'] })), [m1, i1]);
});

test('authors filter', () => {
  const { db, ig, md } = seededDb();
  const a = String(insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z', { author_id: '111' }));
  insertPost(db, ig, 'instagram', '2026-12-02T11:00:00.000Z', { author_id: '222' });
  const c = String(insertPost(db, md, 'mastodon', '2026-12-02T12:00:00.000Z', { author_id: '333' }));
  insertPost(db, md, 'mastodon', '2026-12-02T13:00:00.000Z', { author_id: '111' }); // same id, other platform
  assert.deepEqual(ids(queryFeed(db, { authors: ['instagram:111'] })), [a]);
  assert.deepEqual(ids(queryFeed(db, { authors: ['instagram:111', 'mastodon:333'] })), [c, a]);
});

test('combined filters AND together', () => {
  const { db, ig, md } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-01T10:00:00.000Z', { author_id: '111' }); // wrong day
  const hit = String(insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z', { author_id: '111' }));
  insertPost(db, ig, 'instagram', '2026-12-02T11:00:00.000Z', { author_id: '222' }); // wrong author
  insertPost(db, md, 'mastodon', '2026-12-02T12:00:00.000Z', { author_id: '111' });   // wrong platform
  const page = queryFeed(db, { from: '2026-12-02', to: '2026-12-02', platforms: ['instagram'], authors: ['instagram:111', 'mastodon:111'] });
  assert.deepEqual(ids(page), [hit]);
});

test('posts of disconnected account never returned', () => {
  const { db, ig, md } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z');
  const m = String(insertPost(db, md, 'mastodon', '2026-12-02T11:00:00.000Z'));
  // Simulate leftover rows of a disconnected account: remove the account
  // without the cascade, so only the JOIN can hide its posts.
  db.exec('PRAGMA foreign_keys = OFF');
  db.prepare('DELETE FROM accounts WHERE id = :ig').run({ ig });
  db.exec('PRAGMA foreign_keys = ON');
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM posts').get().n, 2);
  assert.deepEqual(ids(queryFeed(db, {})), [m]);
  assert.deepEqual(listAuthors(db).map((a) => a.platform), ['mastodon']);
});

// ---- listAuthors ---------------------------------------------------------------

test('listAuthors: distinct authors with counts, most posts first, then by handle', () => {
  const { db, ig, md } = seededDb();
  insertPost(db, md, 'mastodon', '2026-12-02T10:00:00.000Z', { author_id: '9', author_handle: '@zed@m.example', author_name: 'Zed' });
  insertPost(db, md, 'mastodon', '2026-12-02T11:00:00.000Z', { author_id: '9', author_handle: '@zed@m.example', author_name: 'Zed' });
  insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z', { author_id: '5', author_handle: 'bob' });
  insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z', { author_id: '6', author_handle: 'alice', author_avatar_url: 'https://media.example.invalid/a.jpg' });
  const authors = listAuthors(db);
  assert.deepEqual(authors, [
    { platform: 'mastodon', author_id: '9', handle: '@zed@m.example', name: 'Zed', avatar_url: null, post_count: 2 },
    { platform: 'instagram', author_id: '6', handle: 'alice', name: null, avatar_url: 'https://media.example.invalid/a.jpg', post_count: 1 },
    { platform: 'instagram', author_id: '5', handle: 'bob', name: null, avatar_url: null, post_count: 1 },
  ]);
  for (const a of authors) assert.deepEqual(validate('AuthorEntry', a), []);
});

test('listAuthors uses the newest handle and name of an author', () => {
  const { db, md } = seededDb();
  insertPost(db, md, 'mastodon', '2026-12-02T10:00:00.000Z', { author_id: '9', author_handle: '@old@m.example', author_name: 'Old' });
  insertPost(db, md, 'mastodon', '2026-12-03T10:00:00.000Z', { author_id: '9', author_handle: '@new@m.example', author_name: 'New' });
  assert.deepEqual(listAuthors(db).map((a) => [a.handle, a.name, a.post_count]), [['@new@m.example', 'New', 2]]);
});

// ---- routes ----------------------------------------------------------------------

async function withRoutes(db, fn) {
  const { logger } = captureLogger();
  const app = createBaseApp();
  app.use('/api', feedRouter({ db, clock: fakeClock() }));
  installErrorHandling(app, { logger });
  const server = await startTestServer(app);
  try {
    await fn(async (path) => {
      const res = await fetch(`${server.baseUrl}${path}`);
      return { status: res.status, body: await res.json() };
    });
  } finally { await server.close(); }
}

const INVALID = { error: { code: 'invalid_filter', message: 'Invalid feed filter.' } };

test('GET /api/feed returns a FeedPage that matches the contract, and pages via next_cursor', async () => {
  const { db, ig, md } = seededDb();
  const p1 = insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z');
  insertMedia(db, p1, 0, 'image', 'https://media.example.invalid/1.jpg', null, 'alt');
  insertPost(db, md, 'mastodon', '2026-12-02T11:00:00.000Z');
  insertPost(db, md, 'mastodon', '2026-12-02T12:00:00.000Z');
  await withRoutes(db, async (get) => {
    const first = await get('/api/feed?limit=2');
    assert.equal(first.status, 200);
    assert.deepEqual(validate('FeedPage', first.body), []);
    assert.equal(first.body.posts.length, 2);
    assert.equal(typeof first.body.next_cursor, 'string');
    const second = await get(`/api/feed?limit=2&cursor=${first.body.next_cursor}`);
    assert.equal(second.status, 200);
    assert.deepEqual(validate('FeedPage', second.body), []);
    assert.deepEqual(second.body.posts.map((p) => p.id), [String(p1)]);
    assert.equal(second.body.next_cursor, null);
  });
});

test('GET /api/feed: filters from the query string (tz, platforms, authors)', async () => {
  const { db, ig, md } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-03T21:59:00.000Z', { author_id: '1' });
  const late = String(insertPost(db, ig, 'instagram', '2026-12-03T22:01:00.000Z', { author_id: '1' }));
  const masto = String(insertPost(db, md, 'mastodon', '2026-12-03T22:05:00.000Z', { author_id: '2' }));
  await withRoutes(db, async (get) => {
    const today = await get('/api/feed?from=2026-12-04&to=2026-12-04&tz=Africa%2FCairo');
    assert.deepEqual(today.body.posts.map((p) => p.id), [masto, late]);
    const onlyIg = await get('/api/feed?from=2026-12-04&to=2026-12-04&tz=Africa%2FCairo&platforms=instagram');
    assert.deepEqual(onlyIg.body.posts.map((p) => p.id), [late]);
    const byAuthor = await get('/api/feed?authors=mastodon%3A2,instagram%3A99');
    assert.deepEqual(byAuthor.body.posts.map((p) => p.id), [masto]);
    assert.equal((await get('/api/feed?tz=UTC')).status, 200);
  });
});

test('invalid cursor → 400 invalid_filter', async () => {
  const { db } = seededDb();
  await withRoutes(db, async (get) => {
    for (const q of ['cursor=nope!', 'cursor=', `cursor=${Buffer.from('{"c":1}').toString('base64url')}`]) {
      const res = await get(`/api/feed?${q}`);
      assert.equal(res.status, 400, q);
      assert.deepEqual(res.body, INVALID);
    }
  });
});

test('limit=0 → 400, and other out-of-range or malformed limits', async () => {
  const { db } = seededDb();
  await withRoutes(db, async (get) => {
    for (const q of ['limit=0', 'limit=101', 'limit=-1', 'limit=2.5', 'limit=abc', 'limit=', 'limit=1&limit=2']) {
      const res = await get(`/api/feed?${q}`);
      assert.equal(res.status, 400, q);
      assert.deepEqual(res.body, INVALID);
    }
    assert.equal((await get('/api/feed?limit=1')).status, 200);
    assert.equal((await get('/api/feed?limit=100')).status, 200);
  });
});

test('from=2026-02-30 → 400, and other bad dates, zones, platforms, authors or keys', async () => {
  const { db } = seededDb();
  await withRoutes(db, async (get) => {
    const bad = [
      'from=2026-02-30', 'to=2026-13-01', 'from=2026-1-01', 'from=2026-12-01T00:00:00Z', 'to=yesterday',
      'tz=Mars%2FOlympus', 'tz=', 'platforms=twitter', 'platforms=', 'platforms=instagram,,mastodon',
      'authors=instagram', 'authors=twitter%3A1', 'authors=instagram%3A', 'authors=',
      'platform=instagram', // typo of "platforms": rejected instead of silently returning everything
    ];
    for (const q of bad) {
      const res = await get(`/api/feed?${q}`);
      assert.equal(res.status, 400, q);
      assert.deepEqual(res.body, INVALID, q);
    }
    assert.equal((await get('/api/feed?from=2028-02-29&to=2028-02-29')).status, 200); // leap day is real
  });
});

test('SQL injection strings as filter values never return all posts', async () => {
  const { db, ig, md } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z');
  insertPost(db, md, 'mastodon', '2026-12-02T11:00:00.000Z');
  await withRoutes(db, async (get) => {
    const attempts = [
      `authors=${encodeURIComponent("x' OR 1=1--")}`,
      `authors=${encodeURIComponent("mastodon:x' OR 1=1--")}`,
      `authors=${encodeURIComponent('instagram:a1") OR 1=1--')}`,
      `platforms=${encodeURIComponent("instagram') OR 1=1--")}`,
      `tz=${encodeURIComponent("UTC' OR 1=1--")}`,
      `from=${encodeURIComponent("2026-12-01' OR 1=1--")}`,
    ];
    for (const q of attempts) {
      const res = await get(`/api/feed?${q}`);
      assert.ok(res.status === 400 || (res.status === 200 && res.body.posts.length === 0), `${q} → ${res.status}`);
    }
    assert.equal(db.prepare('SELECT COUNT(*) AS n FROM posts').get().n, 2); // nothing was dropped either
  });
});

test('GET /api/authors returns an AuthorsResponse that matches the contract', async () => {
  const { db, ig, md } = seededDb();
  insertPost(db, ig, 'instagram', '2026-12-02T10:00:00.000Z', { author_id: '1', author_handle: 'one' });
  insertPost(db, md, 'mastodon', '2026-12-02T10:00:00.000Z', { author_id: '2', author_handle: '@two@m.example', author_name: 'Two' });
  await withRoutes(db, async (get) => {
    const res = await get('/api/authors');
    assert.equal(res.status, 200);
    assert.deepEqual(validate('AuthorsResponse', res.body), []);
    assert.deepEqual(res.body.authors.map((a) => `${a.platform}:${a.author_id}`), ['mastodon:2', 'instagram:1']);
  });
});

test('empty database: empty feed and no authors', async () => {
  const db = openDb(':memory:');
  await withRoutes(db, async (get) => {
    assert.deepEqual((await get('/api/feed')).body, { posts: [], next_cursor: null });
    assert.deepEqual((await get('/api/authors')).body, { authors: [] });
  });
});
