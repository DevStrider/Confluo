import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { openDb, transaction, dbInfo, cleanupExpired } from '../src/db/db.js';

function tempDbPath() {
  const dir = mkdtempSync(join(tmpdir(), 'confluo-db-'));
  return { path: join(dir, 'nested', 'test.db'), cleanup: () => rmSync(dir, { recursive: true, force: true }) };
}

const T0 = '2026-12-01T10:00:00.000Z';

function seedAccountWithPost(db) {
  db.prepare(`INSERT INTO accounts (platform, platform_user_id, handle, access_token, token_issued_at, connected_at, updated_at)
              VALUES ('mastodon', 'u1', '@a@m.example', 'tok', :t, :t, :t)`).run({ t: T0 });
  const accountId = db.prepare('SELECT id FROM accounts').get().id;
  db.prepare(`INSERT INTO posts (account_id, platform, platform_post_id, author_id, author_handle, created_at, first_fetched_at, last_fetched_at)
              VALUES (:a, 'mastodon', 'p1', 'x', '@x@m.example', :t, :t, :t)`).run({ a: accountId, t: T0 });
  const postId = db.prepare('SELECT id FROM posts').get().id;
  db.prepare("INSERT INTO media (post_id, position, type, url) VALUES (:p, 0, 'image', 'https://media.example.invalid/1.jpg')").run({ p: postId });
  return { accountId, postId };
}

test('file db uses WAL and foreign keys (and creates the parent folder)', () => {
  const { path, cleanup } = tempDbPath();
  try {
    const db = openDb(path);
    assert.deepEqual(dbInfo(db), { journalMode: 'wal', foreignKeys: true });
    db.close();
  } finally { cleanup(); }
});

test('busy_timeout is 5000', () => {
  const db = openDb(':memory:');
  assert.equal(db.prepare('PRAGMA busy_timeout').get().timeout, 5000);
});

test('deleting an account cascades to posts and media', () => {
  const db = openDb(':memory:');
  const { accountId } = seedAccountWithPost(db);
  db.prepare('DELETE FROM accounts WHERE id = :id').run({ id: accountId });
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM posts').get().n, 0);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM media').get().n, 0);
});

test('unique (account_id, platform_post_id) rejects a duplicate post', () => {
  const db = openDb(':memory:');
  const { accountId } = seedAccountWithPost(db);
  assert.throws(() => db.prepare(`INSERT INTO posts (account_id, platform, platform_post_id, author_id, author_handle, created_at, first_fetched_at, last_fetched_at)
    VALUES (:a, 'mastodon', 'p1', 'x', '@x', :t, :t, :t)`).run({ a: accountId, t: T0 }), /UNIQUE/);
});

test('check constraints reject unknown media types and platforms', () => {
  const db = openDb(':memory:');
  const { postId } = seedAccountWithPost(db);
  assert.throws(() => db.prepare("INSERT INTO media (post_id, position, type, url) VALUES (:p, 1, 'audio', NULL)").run({ p: postId }), /CHECK/);
  assert.throws(() => db.prepare(`INSERT INTO accounts (platform, platform_user_id, handle, access_token, token_issued_at, connected_at, updated_at)
    VALUES ('x', 'u', 'h', 't', :t, :t, :t)`).run({ t: T0 }), /CHECK/);
});

test('transaction rolls back on throw', () => {
  const db = openDb(':memory:');
  seedAccountWithPost(db);
  assert.throws(() => transaction(db, () => {
    db.prepare('DELETE FROM media').run();
    throw new Error('boom');
  }), /boom/);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM media').get().n, 1);
  assert.equal(db.isTransaction, false);
});

test('transaction commits and returns the callback value', () => {
  const db = openDb(':memory:');
  seedAccountWithPost(db);
  const result = transaction(db, () => db.prepare('DELETE FROM media').run().changes);
  assert.equal(result, 1);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM media').get().n, 0);
});

test('migration is idempotent', () => {
  const { path, cleanup } = tempDbPath();
  try {
    openDb(path).close();
    const db = openDb(path);
    assert.equal(db.prepare('PRAGMA user_version').get().user_version, 1);
    db.close();
  } finally { cleanup(); }
});

test('cleanupExpired removes expired/used rows and old sync_runs, keeps fresh ones', () => {
  const db = openDb(':memory:');
  const now = new Date('2026-12-10T12:00:00.000Z');
  const past = '2026-12-10T11:00:00.000Z';
  const future = '2026-12-10T13:00:00.000Z';
  db.prepare(`INSERT INTO pairing_codes (code_hash, expires_at, used_at, created_at) VALUES
    ('a', :past, NULL, :past), ('b', :future, :past, :past), ('c', :future, NULL, :past)`).run({ past, future });
  db.prepare("INSERT INTO sessions (token_hash, device_name, created_at, last_used_at, expires_at) VALUES ('s', 'd', :p, :p, :f)").run({ p: past, f: future });
  db.prepare(`INSERT INTO oauth_states (state, platform, session_id, expires_at, used_at, created_at) VALUES
    ('s1', 'mastodon', 1, :past, NULL, :past), ('s2', 'mastodon', 1, :future, :past, :past), ('s3', 'instagram', 1, :future, NULL, :past)`).run({ past, future });
  db.prepare(`INSERT INTO pending_connections (handoff_hash, session_id, platform, platform_user_id, handle, access_token, token_issued_at, expires_at, used_at, created_at) VALUES
    ('h1', 1, 'mastodon', 'u', 'h', 't', :past, :past, NULL, :past), ('h2', 1, 'mastodon', 'u', 'h', 't', :past, :future, NULL, :past)`).run({ past, future });
  db.prepare(`INSERT INTO sync_runs (platform, started_at, outcome) VALUES
    ('mastodon', '2026-12-02T12:00:00.000Z', 'success'), ('mastodon', '2026-12-04T12:00:00.000Z', 'success')`).run();

  cleanupExpired(db, now);

  assert.deepEqual(db.prepare('SELECT code_hash FROM pairing_codes ORDER BY code_hash').all().map((r) => r.code_hash), ['c']);
  assert.deepEqual(db.prepare('SELECT state FROM oauth_states').all().map((r) => r.state), ['s3']);
  assert.deepEqual(db.prepare('SELECT handoff_hash FROM pending_connections').all().map((r) => r.handoff_hash), ['h2']);
  assert.deepEqual(db.prepare('SELECT started_at FROM sync_runs').all().map((r) => r.started_at), ['2026-12-04T12:00:00.000Z']);
});
