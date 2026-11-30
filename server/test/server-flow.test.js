// End-to-end through HTTP: pair → refresh (stubbed platforms) → feed → authors → diagnostics.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { openDb } from '../src/db/db.js';
import { createApp } from '../src/index.js';
import { createPairingCode, redeemPairingCode } from '../src/security/pairing.js';
import { fakeClock, captureLogger, startTestServer } from './helpers.js';
import { validate } from './support/contract.js';

const T0 = '2026-12-01T10:00:00.000Z';

function post(id, createdAt) {
  return {
    platformPostId: id, authorId: 'a1', authorHandle: '@a@m.example.invalid', authorName: 'A', authorAvatarUrl: null,
    text: `post ${id}`, contentWarning: null, sensitive: false, boostedBy: null, permalink: `https://m.example.invalid/${id}`,
    createdAt, editedAt: null, media: [{ type: 'image', url: `https://media.example.invalid/${id}.jpg`, previewUrl: null, altText: null }],
  };
}

test('refresh results are served by feed, authors and diagnostics', async () => {
  const db = openDb(':memory:');
  const clock = fakeClock(T0);
  const { logger } = captureLogger();
  db.prepare(`INSERT INTO accounts (platform, platform_user_id, handle, instance, access_token, token_issued_at, connected_at, updated_at)
              VALUES ('mastodon', 'u1', '@me@m.example.invalid', 'https://m.example.invalid', 'tok', :t, :t, :t)`).run({ t: T0 });
  const platforms = {
    instagram: { fetchLatest: async () => ({ posts: [], skipped: 0, partial: false, metrics: {} }) },
    mastodon: {
      fetchLatest: async () => ({
        posts: [post('1', '2026-12-01T09:00:00.000Z'), post('2', '2026-12-01T09:30:00.000Z')],
        skipped: 0, partial: false,
        metrics: { endpoint: 'GET m.example.invalid/api/v1/timelines/home', status: 200, latencyMs: 87, bytes: 4321, attempts: 1 },
      }),
    },
  };
  const server = await startTestServer(createApp({ db, clock, logger, platforms, config: { publicUrl: 'https://x.example.invalid' } }));
  try {
    const token = redeemPairingCode(db, { code: createPairingCode(db, clock.now()), deviceName: 'p', now: clock.now() }).sessionToken;
    const get = async (path, method = 'GET') => {
      const res = await fetch(`${server.baseUrl}${path}`, { method, headers: { authorization: `Bearer ${token}` } });
      assert.equal(res.status, 200, path);
      return res.json();
    };
    await get('/api/refresh', 'POST');

    const feed = await get('/api/feed?limit=1');
    assert.deepEqual(validate('FeedPage', feed), []);
    assert.equal(feed.posts[0].platform_post_id, '2');
    const page2 = await get(`/api/feed?limit=1&cursor=${feed.next_cursor}`);
    assert.equal(page2.posts[0].platform_post_id, '1');
    assert.equal(page2.next_cursor, null);

    const authors = await get('/api/authors');
    assert.deepEqual(validate('AuthorsResponse', authors), []);
    assert.equal(authors.authors[0].post_count, 2);

    const diag = await get('/api/diagnostics');
    assert.deepEqual(validate('Diagnostics', diag), []);
    const m = diag.platforms.find((p) => p.platform === 'mastodon');
    assert.equal(m.connected, true);
    assert.equal(m.last_synced_at, T0);
    assert.deepEqual(
      { ...m.recent_runs[0] },
      { started_at: T0, endpoint: 'GET m.example.invalid/api/v1/timelines/home', outcome: 'success', attempts: 1, http_status: 200,
        latency_ms: 87, response_bytes: 4321, fetched: 2, inserted: 2, updated: 0, skipped: 0, error: null },
    );
    assert.equal(diag.db.total_posts, 2);
  } finally { await server.close(); }
});

test('feed rejects dates outside years 1970–2999', async () => {
  const db = openDb(':memory:');
  const clock = fakeClock(T0);
  const { logger } = captureLogger();
  const server = await startTestServer(createApp({ db, clock, logger, config: { publicUrl: 'https://x.example.invalid' } }));
  try {
    const token = redeemPairingCode(db, { code: createPairingCode(db, clock.now()), deviceName: 'p', now: clock.now() }).sessionToken;
    for (const q of ['to=9999-12-31', 'from=1969-12-31']) {
      const res = await fetch(`${server.baseUrl}/api/feed?${q}`, { headers: { authorization: `Bearer ${token}` } });
      assert.equal(res.status, 400, q);
    }
  } finally { await server.close(); }
});
