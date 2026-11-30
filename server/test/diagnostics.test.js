// Tests for getDiagnostics and GET /api/diagnostics. sync_runs rows are seeded
// exactly as the refresh service records them, so every number in the output
// must come from a stored row or a COUNT(*), never from a default.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { openDb } from '../src/db/db.js';
import { createBaseApp, installErrorHandling } from '../src/index.js';
import { getDiagnostics } from '../src/services/diagnostics.js';
import { feedRouter } from '../src/routes/feed-routes.js';
import { startTestServer, fakeClock, captureLogger } from './helpers.js';
import { validate } from './support/contract.js';

const T0 = '2026-12-01T10:00:00.000Z';
const NOW = new Date('2026-12-03T10:16:00.000Z');

function insertAccount(db, platform, { status = 'ok', lastSyncedAt = null } = {}) {
  return Number(db.prepare(`INSERT INTO accounts (platform, platform_user_id, handle, access_token, token_issued_at,
      status, last_synced_at, connected_at, updated_at)
    VALUES (:platform, 'me', 'me', 'tok', :t, :status, :lastSyncedAt, :t, :t)`)
    .run({ platform, status, lastSyncedAt, t: T0 }).lastInsertRowid);
}

let postSeq = 0;
function insertPosts(db, accountId, platform, count) {
  for (let i = 0; i < count; i += 1) {
    postSeq += 1;
    db.prepare(`INSERT INTO posts (account_id, platform, platform_post_id, author_id, author_handle, created_at,
        first_fetched_at, last_fetched_at)
      VALUES (:accountId, :platform, :pid, 'a', 'a', :t, :t, :t)`).run({ accountId, platform, pid: `p${postSeq}`, t: T0 });
  }
}

const RUN_DEFAULTS = {
  platform: 'instagram', started_at: '2026-12-03T10:15:01.700Z', finished_at: '2026-12-03T10:15:02.120Z',
  outcome: 'success', endpoint: 'GET graph.instagram.com/v27.0/me/media', attempts: 1, http_status: 200,
  latency_ms: 412, response_bytes: 18234, fetched_count: 25, inserted_count: 3, updated_count: 22,
  skipped_count: 0, error_code: null, error_message: null,
};

function insertRun(db, overrides = {}) {
  db.prepare(`INSERT INTO sync_runs (platform, started_at, finished_at, outcome, endpoint, attempts, http_status,
      latency_ms, response_bytes, fetched_count, inserted_count, updated_count, skipped_count, error_code, error_message)
    VALUES (:platform, :started_at, :finished_at, :outcome, :endpoint, :attempts, :http_status, :latency_ms,
      :response_bytes, :fetched_count, :inserted_count, :updated_count, :skipped_count, :error_code, :error_message)`)
    .run({ ...RUN_DEFAULTS, ...overrides });
}

const platformOf = (d, name) => d.platforms.find((p) => p.platform === name);

test('diagnostics reflects real sync_runs', () => {
  const db = openDb(':memory:');
  insertAccount(db, 'instagram', { lastSyncedAt: '2026-12-03T10:15:02.120Z' });
  insertRun(db, { started_at: '2026-12-03T09:00:00.000Z', latency_ms: 999, response_bytes: 1 });
  insertRun(db); // newest
  const d = getDiagnostics(db, NOW);
  assert.deepEqual(validate('Diagnostics', d), []);
  const ig = platformOf(d, 'instagram');
  assert.equal(ig.connected, true);
  assert.equal(ig.status, 'ok');
  assert.equal(ig.last_synced_at, '2026-12-03T10:15:02.120Z');
  assert.deepEqual(ig.recent_runs[0], {
    started_at: '2026-12-03T10:15:01.700Z', endpoint: 'GET graph.instagram.com/v27.0/me/media', outcome: 'success',
    attempts: 1, http_status: 200, latency_ms: 412, response_bytes: 18234,
    fetched: 25, inserted: 3, updated: 22, skipped: 0, error: null,
  });
  assert.equal(ig.recent_runs[1].latency_ms, 999);
});

test('recent_runs holds the last 5 runs per platform, newest first', () => {
  const db = openDb(':memory:');
  for (let m = 0; m < 7; m += 1) insertRun(db, { started_at: `2026-12-03T10:0${m}:00.000Z`, latency_ms: m });
  insertRun(db, { platform: 'mastodon', endpoint: 'GET mastodon.social/api/v1/timelines/home', started_at: '2026-12-03T11:00:00.000Z' });
  const d = getDiagnostics(db, NOW);
  assert.deepEqual(platformOf(d, 'instagram').recent_runs.map((r) => r.latency_ms), [6, 5, 4, 3, 2]);
  assert.equal(platformOf(d, 'mastodon').recent_runs.length, 1);
});

test('endpoint has no query string', () => {
  const db = openDb(':memory:');
  insertRun(db, { platform: 'mastodon', endpoint: 'GET mastodon.social/api/v1/timelines/home?limit=40&max_id=1' });
  const [run] = platformOf(getDiagnostics(db, NOW), 'mastodon').recent_runs;
  assert.equal(run.endpoint, 'GET mastodon.social/api/v1/timelines/home');
});

test('error message is the sanitised one stored with the run', () => {
  const db = openDb(':memory:');
  insertRun(db, {
    platform: 'mastodon', outcome: 'error', http_status: 401, response_bytes: 54, fetched_count: 0, inserted_count: 0,
    updated_count: 0, error_code: 'auth_expired', error_message: 'Mastodon login expired. Reconnect the account.',
  });
  const [run] = platformOf(getDiagnostics(db, NOW), 'mastodon').recent_runs;
  assert.deepEqual(run.error, { code: 'auth_expired', message: 'Mastodon login expired. Reconnect the account.' });
});

test('failed run has null http_status and response_bytes, attempts 2', () => {
  const db = openDb(':memory:');
  insertRun(db, {
    outcome: 'error', attempts: 2, http_status: null, latency_ms: 21003, response_bytes: null,
    fetched_count: 0, inserted_count: 0, updated_count: 0, skipped_count: 0,
    error_code: 'timeout', error_message: 'Instagram did not respond in time.',
  });
  const [run] = platformOf(getDiagnostics(db, NOW), 'instagram').recent_runs;
  assert.equal(run.outcome, 'error');
  assert.equal(run.attempts, 2);
  assert.equal(run.http_status, null);
  assert.equal(run.response_bytes, null);
  assert.equal(run.latency_ms, 21003);
  assert.deepEqual(validate('SyncRun', run), []);
});

test('partial run reported as partial', () => {
  const db = openDb(':memory:');
  insertRun(db, { platform: 'mastodon', outcome: 'partial', http_status: 206, error_code: 'partial', error_message: 'Mastodon is still building the feed.' });
  const [run] = platformOf(getDiagnostics(db, NOW), 'mastodon').recent_runs;
  assert.equal(run.outcome, 'partial');
  assert.equal(run.http_status, 206);
  assert.equal(run.error.code, 'partial');
});

test('NULL measurements stay null, never 0', () => {
  const db = openDb(':memory:');
  insertRun(db, {
    outcome: 'skipped', endpoint: null, attempts: null, http_status: null, latency_ms: null, response_bytes: null,
    fetched_count: null, inserted_count: null, updated_count: null, skipped_count: null,
  });
  const [run] = platformOf(getDiagnostics(db, NOW), 'instagram').recent_runs;
  assert.deepEqual(run, {
    started_at: RUN_DEFAULTS.started_at, endpoint: null, outcome: 'skipped', attempts: null, http_status: null,
    latency_ms: null, response_bytes: null, fetched: null, inserted: null, updated: null, skipped: null, error: null,
  });
  assert.deepEqual(validate('SyncRun', run), []);
});

test('totals match COUNT(*)', () => {
  const db = openDb(':memory:');
  insertPosts(db, insertAccount(db, 'instagram'), 'instagram', 3);
  insertPosts(db, insertAccount(db, 'mastodon'), 'mastodon', 5);
  const d = getDiagnostics(db, NOW);
  const count = (sql) => db.prepare(sql).get().n;
  assert.equal(d.db.total_posts, count('SELECT COUNT(*) AS n FROM posts'));
  assert.deepEqual(d.db.posts_by_platform, {
    instagram: count("SELECT COUNT(*) AS n FROM posts WHERE platform = 'instagram'"),
    mastodon: count("SELECT COUNT(*) AS n FROM posts WHERE platform = 'mastodon'"),
  });
  assert.deepEqual(d.db.posts_by_platform, { instagram: 3, mastodon: 5 });
});

test('database facts come from dbInfo, server_time from the given clock', () => {
  const db = openDb(':memory:');
  const d = getDiagnostics(db, NOW);
  assert.equal(d.server_time, '2026-12-03T10:16:00.000Z');
  assert.deepEqual(d.db, { total_posts: 0, posts_by_platform: { instagram: 0, mastodon: 0 }, journal_mode: 'memory', foreign_keys: true });
});

test('never-connected platform: connected false, status null, recent_runs []', () => {
  const db = openDb(':memory:');
  insertAccount(db, 'instagram', { status: 'reauth_required' });
  const d = getDiagnostics(db, NOW);
  assert.deepEqual(d.platforms.map((p) => p.platform), ['instagram', 'mastodon']);
  assert.deepEqual(platformOf(d, 'mastodon'), { platform: 'mastodon', connected: false, status: null, last_synced_at: null, recent_runs: [] });
  assert.equal(platformOf(d, 'instagram').status, 'reauth_required');
  assert.equal(platformOf(d, 'instagram').last_synced_at, null);
  assert.deepEqual(validate('Diagnostics', d), []);
});

test('GET /api/diagnostics returns Diagnostics that match the contract', async () => {
  const db = openDb(':memory:');
  insertPosts(db, insertAccount(db, 'instagram', { lastSyncedAt: T0 }), 'instagram', 2);
  insertRun(db);
  insertRun(db, { started_at: '2026-12-03T10:20:00.000Z', outcome: 'error', attempts: 2, http_status: null, response_bytes: null, error_code: 'network', error_message: 'Could not reach Instagram.' });
  const { logger } = captureLogger();
  const app = createBaseApp();
  app.use('/api', feedRouter({ db, clock: fakeClock('2026-12-03T10:30:00.000Z') }));
  installErrorHandling(app, { logger });
  const server = await startTestServer(app);
  try {
    const res = await fetch(`${server.baseUrl}/api/diagnostics`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.deepEqual(validate('Diagnostics', body), []);
    assert.equal(body.server_time, '2026-12-03T10:30:00.000Z');
    assert.equal(body.db.total_posts, 2);
    assert.deepEqual(body.platforms[0].recent_runs.map((r) => r.outcome), ['error', 'success']);
  } finally { await server.close(); }
});
