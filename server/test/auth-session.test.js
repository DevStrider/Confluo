import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, readFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createApp } from '../src/index.js';
import { openDb } from '../src/db/db.js';
import { createPairingCode, redeemPairingCode } from '../src/security/pairing.js';
import { revokeSession, listSessions } from '../src/security/sessions.js';
import { startTestServer, fakeClock, captureLogger } from './helpers.js';

const MIN = 60_000;
const DAY = 24 * 60 * MIN;

async function setup({ dbPath = ':memory:' } = {}) {
  const db = openDb(dbPath);
  const clock = fakeClock('2026-12-01T10:00:00.000Z');
  const { logger, text } = captureLogger();
  const server = await startTestServer(createApp({ db, clock, logger }));
  const call = (method, path, { body, token, headers = {} } = {}) => fetch(`${server.baseUrl}${path}`, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
    body: body ? JSON.stringify(body) : undefined,
  });
  const pair = async () => {
    const code = createPairingCode(db, clock.now());
    const res = await call('POST', '/api/pair', { body: { code, device_name: 'Test iPhone' } });
    return { res, body: await res.json(), code };
  };
  return { db, clock, call, pair, logs: text, close: async () => { await server.close(); db.close(); } };
}

test('pair with valid code returns token and stores only its hash', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'confluo-pair-'));
  const dbPath = join(dir, 'confluo.db');
  const t = await setup({ dbPath });
  try {
    const { res, body } = await t.pair();
    assert.equal(res.status, 201);
    assert.match(body.session_token, /^[A-Za-z0-9_-]{43}$/);
    assert.equal(body.expires_at, new Date(t.clock.now().getTime() + 30 * DAY).toISOString());
    const row = t.db.prepare('SELECT token_hash, device_name FROM sessions').get();
    assert.notEqual(row.token_hash, body.session_token);
    assert.equal(row.device_name, 'Test iPhone');
    t.db.exec('PRAGMA wal_checkpoint(FULL)');
    for (const f of [dbPath, `${dbPath}-wal`]) {
      if (existsSync(f)) assert.ok(!readFileSync(f).includes(Buffer.from(body.session_token)), `token found in ${f}`);
    }
  } finally { await t.close(); rmSync(dir, { recursive: true, force: true }); }
});

test('the session token works as a bearer token', async () => {
  const t = await setup();
  try {
    const { body } = await t.pair();
    const res = await t.call('POST', '/api/session/logout', { token: body.session_token });
    assert.equal(res.status, 204);
  } finally { await t.close(); }
});

test('pairing code is single-use', async () => {
  const t = await setup();
  try {
    const { code } = await t.pair();
    const res = await t.call('POST', '/api/pair', { body: { code, device_name: 'Again' } });
    assert.equal(res.status, 400);
    assert.deepEqual(await res.json(), { error: { code: 'invalid_code', message: 'That pairing code is invalid or expired.' } });
  } finally { await t.close(); }
});

test('pairing code expires after 10 minutes', async () => {
  const t = await setup();
  try {
    const code = createPairingCode(t.db, t.clock.now());
    t.clock.advance(10 * MIN + 1000);
    const res = await t.call('POST', '/api/pair', { body: { code, device_name: 'Late' } });
    assert.equal(res.status, 400);
  } finally { await t.close(); }
});

test('wrong pairing code is rejected', async () => {
  const t = await setup();
  try {
    const res = await t.call('POST', '/api/pair', { body: { code: 'ZZZZ-ZZZZ', device_name: 'x' } });
    assert.equal(res.status, 400);
    assert.equal((await res.json()).error.code, 'invalid_code');
  } finally { await t.close(); }
});

test('code input is normalised', async () => {
  const db = openDb(':memory:');
  const now = new Date('2026-12-01T10:00:00.000Z');
  const code = createPairingCode(db, now);
  const typed = ` ${code.toLowerCase().replace('-', ' ')} `;
  const out = redeemPairingCode(db, { code: typed, deviceName: 'x', now });
  assert.ok(out.sessionToken);
});

test('6th pair attempt within 15 min → 429', async () => {
  const t = await setup();
  try {
    for (let i = 0; i < 5; i += 1) {
      const res = await t.call('POST', '/api/pair', { body: { code: 'WRONG000', device_name: 'x' } });
      assert.equal(res.status, 400);
    }
    const res = await t.call('POST', '/api/pair', { body: { code: 'WRONG000', device_name: 'x' } });
    assert.equal(res.status, 429);
    assert.equal((await res.json()).error.code, 'too_many_attempts');
    t.clock.advance(15 * MIN + 1000);
    const later = await t.call('POST', '/api/pair', { body: { code: 'WRONG000', device_name: 'x' } });
    assert.equal(later.status, 400);
  } finally { await t.close(); }
});

test('failed pair attempts never log the code', async () => {
  const t = await setup();
  try {
    await t.call('POST', '/api/pair', { body: { code: 'SECRETCODE42', device_name: 'x' } });
    assert.ok(!t.logs().includes('SECRETCODE42'));
  } finally { await t.close(); }
});

test('request without bearer → 401', async () => {
  const t = await setup();
  try {
    const res = await t.call('POST', '/api/session/logout');
    assert.equal(res.status, 401);
    assert.deepEqual(await res.json(), { error: { code: 'unauthenticated', message: 'Please pair this device again.' } });
    const bad = await t.call('POST', '/api/session/logout', { token: 'not-a-real-token' });
    assert.equal(bad.status, 401);
  } finally { await t.close(); }
});

test('expired session (30 days + 1s) → 401', async () => {
  const t = await setup();
  try {
    const { body } = await t.pair();
    t.clock.advance(30 * DAY + 1000);
    const res = await t.call('POST', '/api/session/logout', { token: body.session_token });
    assert.equal(res.status, 401);
  } finally { await t.close(); }
});

test('revoked session → 401', async () => {
  const t = await setup();
  try {
    const { body } = await t.pair();
    const [session] = listSessions(t.db);
    revokeSession(t.db, session.id, t.clock.now());
    const res = await t.call('POST', '/api/session/logout', { token: body.session_token });
    assert.equal(res.status, 401);
  } finally { await t.close(); }
});

test('logout revokes current session', async () => {
  const t = await setup();
  try {
    const { body } = await t.pair();
    assert.equal((await t.call('POST', '/api/session/logout', { token: body.session_token })).status, 204);
    assert.equal((await t.call('POST', '/api/session/logout', { token: body.session_token })).status, 401);
  } finally { await t.close(); }
});

test('last_used_at updated at most once per minute', async () => {
  const t = await setup();
  try {
    const { body } = await t.pair();
    const lastUsed = () => t.db.prepare('SELECT last_used_at FROM sessions').get().last_used_at;
    const first = lastUsed();
    t.clock.advance(30_000);
    await t.call('GET', '/api/nothing-here', { token: body.session_token });
    assert.equal(lastUsed(), first);
    t.clock.advance(31_000);
    await t.call('GET', '/api/nothing-here', { token: body.session_token });
    assert.equal(lastUsed(), t.clock.now().toISOString());
  } finally { await t.close(); }
});

test('listSessions never exposes hashes', () => {
  const db = openDb(':memory:');
  const now = new Date('2026-12-01T10:00:00.000Z');
  redeemPairingCode(db, { code: createPairingCode(db, now), deviceName: 'A', now });
  const [s] = listSessions(db);
  assert.deepEqual(Object.keys(s).sort(), ['created_at', 'device_name', 'expires_at', 'id', 'last_used_at', 'revoked_at']);
});
