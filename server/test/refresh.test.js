import { test } from 'node:test';
import assert from 'node:assert/strict';
import { openDb } from '../src/db/db.js';
import { createRefresher } from '../src/services/refresh.js';
import { UpstreamError } from '../src/platforms/errors.js';
import { createApp } from '../src/index.js';
import { createPairingCode, redeemPairingCode } from '../src/security/pairing.js';
import { fakeClock, captureLogger, startTestServer } from './helpers.js';
import { validate } from './support/contract.js';

const T0 = '2026-12-01T10:00:00.000Z';
const count = (db, table) => db.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get().n;

function seedAccount(db, platform, { userId = `${platform}-user`, issuedAt = T0, expiresAt = null } = {}) {
  db.prepare(`INSERT INTO accounts (platform, platform_user_id, handle, display_name, instance, access_token, token_issued_at, token_expires_at, connected_at, updated_at)
              VALUES (:platform, :userId, :handle, 'Name', :instance, :token, :issuedAt, :expiresAt, :t, :t)`).run({
    platform, userId, handle: platform === 'mastodon' ? '@me@m.example.invalid' : 'me_ig', instance: platform === 'mastodon' ? 'https://m.example.invalid' : null,
    token: `${platform}-token`, issuedAt, expiresAt, t: T0,
  });
  return db.prepare('SELECT id FROM accounts WHERE platform = :platform').get({ platform }).id;
}

function post(id, extra = {}) {
  return {
    platformPostId: id, authorId: 'a1', authorHandle: '@a@m.example.invalid', authorName: 'A', authorAvatarUrl: null,
    text: `text ${id}`, contentWarning: null, sensitive: false, boostedBy: null, permalink: `https://m.example.invalid/${id}`,
    createdAt: '2026-12-01T09:00:00.000Z', editedAt: null,
    media: [{ type: 'image', url: `https://media.example.invalid/${id}.jpg`, previewUrl: null, altText: null }], ...extra,
  };
}

const metrics = (extra = {}) => ({ endpoint: 'GET m.example.invalid/api/v1/timelines/home', status: 200, latencyMs: 42, bytes: 1234, attempts: 1, ...extra });
const ok = (posts, extra = {}) => async () => ({ posts, skipped: 0, partial: false, metrics: metrics(), ...extra });

function setup({ instagram, mastodon, oauth, budgetMs } = {}) {
  const db = openDb(':memory:');
  const clock = fakeClock(T0);
  const { logger } = captureLogger();
  const calls = { instagram: 0, mastodon: 0 };
  const wrap = (name, fn) => ({ fetchLatest: async (args) => { calls[name] += 1; return (fn ?? ok([]))(args); } });
  const platforms = { instagram: wrap('instagram', instagram), mastodon: wrap('mastodon', mastodon) };
  const refresher = createRefresher({ db, platforms, oauth, clock, logger, budgetMs });
  return { db, clock, calls, refresher, platforms };
}

const byPlatform = (result, p) => result.platforms.find((x) => x.platform === p);

test('refresh stores posts and returns a contract-valid result', async () => {
  const t = setup({ mastodon: ok([post('1'), post('2')]), instagram: ok([post('i1')]) });
  seedAccount(t.db, 'mastodon');
  seedAccount(t.db, 'instagram');
  const result = await t.refresher.refresh();
  assert.deepEqual(validate('RefreshResult', result), []);
  assert.deepEqual(
    { ...byPlatform(result, 'mastodon') },
    { platform: 'mastodon', outcome: 'success', fetched: 2, inserted: 2, updated: 0, skipped: 0, attempts: 1, http_status: 200, latency_ms: 42, response_bytes: 1234, error: null },
  );
  assert.equal(count(t.db, 'posts'), 3);
  assert.equal(count(t.db, 'media'), 3);
  assert.equal(count(t.db, 'sync_runs'), 2);
  assert.equal(t.db.prepare("SELECT last_synced_at FROM accounts WHERE platform = 'mastodon'").get().last_synced_at, T0);
});

test('second identical refresh after cooldown inserts 0 and keeps row counts', async () => {
  const t = setup({ mastodon: ok([post('1'), post('2')]) });
  seedAccount(t.db, 'mastodon');
  await t.refresher.refresh();
  t.clock.advance(31_000);
  const second = await t.refresher.refresh();
  assert.equal(byPlatform(second, 'mastodon').inserted, 0);
  assert.equal(byPlatform(second, 'mastodon').updated, 2);
  assert.equal(count(t.db, 'posts'), 2);
  assert.equal(count(t.db, 'media'), 2);
});

test('refresh within 30s → cooldown error with retry_after_s', async () => {
  const t = setup();
  seedAccount(t.db, 'mastodon');
  await t.refresher.refresh();
  t.clock.advance(10_000);
  await assert.rejects(t.refresher.refresh(), (err) => err.status === 429 && err.code === 'refresh_cooldown' && err.extra.retry_after_s === 20);
  assert.equal(t.calls.mastodon, 1);
});

test('changed caption updates in place; media replaced', async () => {
  let version = 1;
  const t = setup({
    mastodon: async () => ({
      posts: [post('1', version === 1
        ? { text: 'old', media: [{ type: 'image', url: 'https://media.example.invalid/a.jpg', previewUrl: null, altText: null }, { type: 'video', url: null, previewUrl: 'https://media.example.invalid/p.jpg', altText: null }] }
        : { text: 'new', media: [{ type: 'gif', url: 'https://media.example.invalid/g.mp4', previewUrl: null, altText: 'cat' }] })],
      skipped: 0, partial: false, metrics: metrics(),
    }),
  });
  seedAccount(t.db, 'mastodon');
  await t.refresher.refresh();
  const id = t.db.prepare('SELECT id FROM posts').get().id;
  version = 2;
  t.clock.advance(31_000);
  await t.refresher.refresh();
  const row = t.db.prepare('SELECT id, content_text, first_fetched_at, last_fetched_at FROM posts').get();
  assert.equal(row.id, id);
  assert.equal(row.content_text, 'new');
  assert.notEqual(row.first_fetched_at, row.last_fetched_at);
  assert.deepEqual(t.db.prepare('SELECT position, type, alt_text FROM media').all().map((m) => ({ ...m })), [{ position: 0, type: 'gif', alt_text: 'cat' }]);
});

test('failure mid-upsert rolls back that platform only', async () => {
  const t = setup({
    instagram: ok([post('i1'), post('i2', { media: [{ type: 'audio', url: 'https://x.example.invalid/a.mp3', previewUrl: null, altText: null }] })]),
    mastodon: ok([post('m1')]),
  });
  seedAccount(t.db, 'instagram');
  seedAccount(t.db, 'mastodon');
  const result = await t.refresher.refresh();
  assert.equal(byPlatform(result, 'instagram').outcome, 'error');
  assert.equal(byPlatform(result, 'instagram').error.code, 'invalid_payload');
  assert.equal(t.db.prepare("SELECT COUNT(*) AS n FROM posts WHERE platform = 'instagram'").get().n, 0);
  assert.equal(t.db.prepare("SELECT COUNT(*) AS n FROM posts WHERE platform = 'mastodon'").get().n, 1);
  assert.equal(t.db.prepare("SELECT last_synced_at FROM accounts WHERE platform = 'instagram'").get().last_synced_at, null);
});

test('timeout on instagram keeps mastodon results; recorded in sync_runs', async () => {
  const t = setup({
    instagram: async () => { throw new UpstreamError('timeout', 'slow', { endpoint: 'GET graph.instagram.com/v27.0/me/media', attempts: 2, latencyMs: 20_100 }); },
    mastodon: ok([post('m1')]),
  });
  seedAccount(t.db, 'instagram');
  seedAccount(t.db, 'mastodon');
  const result = await t.refresher.refresh();
  const ig = byPlatform(result, 'instagram');
  assert.equal(ig.outcome, 'error');
  assert.deepEqual(ig.error, { code: 'timeout', message: 'Instagram did not respond in time.' });
  assert.equal(ig.http_status, null);
  assert.equal(ig.response_bytes, null);
  assert.equal(ig.attempts, 2);
  assert.equal(byPlatform(result, 'mastodon').inserted, 1);
  const run = t.db.prepare("SELECT * FROM sync_runs WHERE platform = 'instagram'").get();
  assert.equal(run.outcome, 'error');
  assert.equal(run.error_code, 'timeout');
  assert.equal(run.attempts, 2);
  assert.equal(run.http_status, null);
  assert.equal(run.endpoint, 'GET graph.instagram.com/v27.0/me/media');
});

test('auth_expired sets reauth_required; a later success sets ok', async () => {
  let fail = true;
  const t = setup({ mastodon: async () => { if (fail) throw new UpstreamError('auth_expired', 'nope', { status: 401, attempts: 1 }); return ok([post('1')])(); } });
  seedAccount(t.db, 'mastodon');
  const r1 = await t.refresher.refresh();
  assert.equal(byPlatform(r1, 'mastodon').error.message, 'Mastodon login expired. Reconnect the account.');
  assert.equal(t.db.prepare('SELECT status FROM accounts').get().status, 'reauth_required');
  fail = false;
  t.clock.advance(31_000);
  await t.refresher.refresh();
  assert.equal(t.db.prepare('SELECT status FROM accounts').get().status, 'ok');
});

test('concurrent refresh calls share one run', async () => {
  let release;
  const gate = new Promise((r) => { release = r; });
  const t = setup({ mastodon: async () => { await gate; return ok([post('1')])(); } });
  seedAccount(t.db, 'mastodon');
  const a = t.refresher.refresh();
  const b = t.refresher.refresh();
  release();
  const [ra, rb] = await Promise.all([a, b]);
  assert.equal(t.calls.mastodon, 1);
  assert.deepEqual(ra, rb);
});

test('refresh with one connected platform', async () => {
  const t = setup({ mastodon: ok([post('1')]) });
  seedAccount(t.db, 'mastodon');
  const result = await t.refresher.refresh();
  assert.deepEqual(result.platforms.map((p) => [p.platform, p.outcome]), [['mastodon', 'success']]);
  assert.equal(t.calls.instagram, 0);
});

test('refresh with nothing connected returns no platforms', async () => {
  const t = setup();
  const result = await t.refresher.refresh();
  assert.deepEqual(result.platforms, []);
});

test('boost of an already stored post does not duplicate', async () => {
  const t = setup({ mastodon: ok([post('orig'), post('orig', { boostedBy: '@friend@m.example.invalid' })]) });
  seedAccount(t.db, 'mastodon');
  const result = await t.refresher.refresh();
  assert.equal(count(t.db, 'posts'), 1);
  assert.equal(byPlatform(result, 'mastodon').inserted, 1);
  assert.equal(byPlatform(result, 'mastodon').fetched, 2);
});

test('instagram token refreshed when due; new token stored', async () => {
  const issuedAt = '2026-10-05T10:00:00.000Z';
  const expiresAt = '2026-12-04T10:00:00.000Z'; // 3 days left
  const refreshed = [];
  const oauth = { instagram: { refreshLongLived: async ({ accessToken, now }) => { refreshed.push(accessToken); return { accessToken: 'ig-token-2', expiresAt: new Date(now.getTime() + 60 * 86_400_000) }; } } };
  let usedToken;
  const t = setup({ oauth, instagram: async ({ accessToken }) => { usedToken = accessToken; return ok([])(); } });
  seedAccount(t.db, 'instagram', { issuedAt, expiresAt });
  await t.refresher.refresh();
  assert.deepEqual(refreshed, ['instagram-token']);
  assert.equal(usedToken, 'ig-token-2');
  const row = t.db.prepare('SELECT access_token, token_issued_at, token_expires_at FROM accounts').get();
  assert.equal(row.access_token, 'ig-token-2');
  assert.equal(row.token_issued_at, T0);
  assert.equal(row.token_expires_at, '2027-01-30T10:00:00.000Z');
});

test('disconnect during fetch commits nothing for that account', async () => {
  let release;
  const gate = new Promise((r) => { release = r; });
  const t = setup({ mastodon: async () => { await gate; return ok([post('1')])(); }, instagram: ok([post('i1')]) });
  seedAccount(t.db, 'mastodon');
  seedAccount(t.db, 'instagram');
  const pending = t.refresher.refresh();
  await new Promise((r) => setImmediate(r));
  t.db.prepare("DELETE FROM accounts WHERE platform = 'mastodon'").run();
  release();
  const result = await pending;
  const m = byPlatform(result, 'mastodon');
  assert.equal(m.outcome, 'skipped');
  assert.equal(m.error.code, 'account_changed');
  assert.equal(t.db.prepare("SELECT COUNT(*) AS n FROM posts WHERE platform = 'mastodon'").get().n, 0);
  assert.equal(byPlatform(result, 'instagram').inserted, 1);
  assert.equal(t.db.prepare("SELECT outcome, error_code FROM sync_runs WHERE platform = 'mastodon'").get().error_code, 'account_changed');
});

test('replacement during fetch does not leak old posts into new account', async () => {
  let release;
  const gate = new Promise((r) => { release = r; });
  const t = setup({ mastodon: async () => { await gate; return ok([post('old-account-post')])(); } });
  seedAccount(t.db, 'mastodon', { userId: 'old-user' });
  const pending = t.refresher.refresh();
  await new Promise((r) => setImmediate(r));
  t.db.prepare("DELETE FROM accounts WHERE platform = 'mastodon'").run();
  seedAccount(t.db, 'mastodon', { userId: 'new-user' });
  release();
  const result = await pending;
  assert.equal(byPlatform(result, 'mastodon').outcome, 'skipped');
  assert.equal(count(t.db, 'posts'), 0);
});

test('refresh deadline', async () => {
  const t = setup({ mastodon: () => new Promise(() => {}), budgetMs: 100 });
  seedAccount(t.db, 'mastodon');
  const started = Date.now();
  const result = await t.refresher.refresh();
  assert.ok(Date.now() - started < 2000);
  assert.equal(byPlatform(result, 'mastodon').outcome, 'error');
  assert.equal(byPlatform(result, 'mastodon').error.code, 'timeout');
});

test('fetchers receive the refresh deadline', async () => {
  let seen;
  const t = setup({ mastodon: async (args) => { seen = args; return ok([])(); } });
  seedAccount(t.db, 'mastodon');
  await t.refresher.refresh();
  assert.ok(seen.deadline instanceof Date);
  assert.ok(seen.deadline.getTime() - Date.now() <= 45_000);
  assert.equal(seen.instance, 'https://m.example.invalid');
  assert.equal(seen.accessToken, 'mastodon-token');
});

test('sync_runs records attempts, null status on network failure, partial on 206', async () => {
  const t = setup({
    instagram: async () => { throw new UpstreamError('network', 'down', { endpoint: 'GET graph.instagram.com/v27.0/me/media', attempts: 2 }); },
    mastodon: ok([post('1')], { partial: true, metrics: metrics({ status: 206 }) }),
  });
  seedAccount(t.db, 'instagram');
  seedAccount(t.db, 'mastodon');
  const result = await t.refresher.refresh();
  const m = byPlatform(result, 'mastodon');
  assert.equal(m.outcome, 'partial');
  assert.equal(m.inserted, 1);
  assert.equal(m.error.code, 'partial');
  const ig = t.db.prepare("SELECT attempts, http_status, response_bytes, latency_ms FROM sync_runs WHERE platform = 'instagram'").get();
  assert.deepEqual({ ...ig }, { attempts: 2, http_status: null, response_bytes: null, latency_ms: null });
  assert.equal(t.db.prepare("SELECT outcome FROM sync_runs WHERE platform = 'mastodon'").get().outcome, 'partial');
});

test('POST /api/refresh returns the result and 429 within the cooldown', async () => {
  const db = openDb(':memory:');
  const clock = fakeClock(T0);
  const { logger } = captureLogger();
  const platforms = { instagram: { fetchLatest: ok([]) }, mastodon: { fetchLatest: ok([post('1')]) } };
  seedAccount(db, 'mastodon');
  const server = await startTestServer(createApp({ db, clock, logger, platforms, config: { publicUrl: 'https://x.example.invalid' } }));
  try {
    const token = redeemPairingCode(db, { code: createPairingCode(db, clock.now()), deviceName: 'p', now: clock.now() }).sessionToken;
    const call = () => fetch(`${server.baseUrl}/api/refresh`, { method: 'POST', headers: { authorization: `Bearer ${token}` } });
    const first = await call();
    assert.equal(first.status, 200);
    assert.deepEqual(validate('RefreshResult', await first.json()), []);
    const second = await call();
    assert.equal(second.status, 429);
    assert.deepEqual(await second.json(), { error: { code: 'refresh_cooldown', message: 'Already up to date.', retry_after_s: 30 } });
    assert.equal((await fetch(`${server.baseUrl}/api/refresh`, { method: 'POST' })).status, 401);
  } finally { await server.close(); }
});
