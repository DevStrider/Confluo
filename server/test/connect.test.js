import { test } from 'node:test';
import assert from 'node:assert/strict';
import { connectHarness } from './support/connect-harness.js';
import { validate } from './support/contract.js';

const MIN = 60_000;

test('start returns authorize_url and stores state bound to session with 10-min expiry', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const res = await h.call('POST', '/api/connect/mastodon/start', { token });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.deepEqual(validate('ConnectStartResponse', body), []);
    const state = new URL(body.authorize_url).searchParams.get('state');
    const row = h.db.prepare('SELECT * FROM oauth_states WHERE state = :state').get({ state });
    assert.equal(row.platform, 'mastodon');
    assert.equal(row.session_id, 1);
    assert.ok(row.code_verifier.length >= 43);
    assert.equal(row.expires_at, new Date(h.clock.now().getTime() + 10 * MIN).toISOString());
  } finally { await h.close(); }
});

test('start requires a session', async () => {
  const h = await connectHarness();
  try {
    assert.equal((await h.call('POST', '/api/connect/mastodon/start')).status, 401);
  } finally { await h.close(); }
});

test('start for unknown platform → 404 unknown_platform', async () => {
  const h = await connectHarness();
  try {
    const res = await h.call('POST', '/api/connect/twitter/start', { token: h.newSession() });
    assert.equal(res.status, 404);
    assert.equal((await res.json()).error.code, 'unknown_platform');
  } finally { await h.close(); }
});

test('callback with unknown, expired, reused or wrong-platform state → error=expired', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const unknown = await h.login('mastodon', token, { tamper: () => 'not-a-state' });
    assert.equal(unknown.location, 'confluo://connect/done?error=expired');

    const start = await (await h.call('POST', '/api/connect/mastodon/start', { token })).json();
    const state = new URL(start.authorize_url).searchParams.get('state');
    h.clock.advance(10 * MIN + 1000);
    const expired = await h.call('GET', `/oauth/mastodon/callback?code=x&state=${state}`);
    assert.equal(expired.headers.get('location'), 'confluo://connect/done?error=expired');

    const ok = await h.login('mastodon', token);
    assert.match(ok.location, /handoff=/);
    const reused = await h.call('GET', `/oauth/mastodon/callback?code=x&state=${ok.state}`);
    assert.equal(reused.headers.get('location'), 'confluo://connect/done?error=expired');

    const ig = await (await h.call('POST', '/api/connect/instagram/start', { token })).json();
    const igState = new URL(ig.authorize_url).searchParams.get('state');
    const wrong = await h.call('GET', `/oauth/mastodon/callback?code=x&state=${igState}`);
    assert.equal(wrong.headers.get('location'), 'confluo://connect/done?error=expired');
  } finally { await h.close(); }
});

test('callback with error=access_denied redirects to ?error=cancelled', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const start = await (await h.call('POST', '/api/connect/instagram/start', { token })).json();
    const state = new URL(start.authorize_url).searchParams.get('state');
    const res = await h.call('GET', `/oauth/instagram/callback?error=access_denied&error_reason=user_denied&state=${state}`);
    assert.equal(res.status, 302);
    assert.equal(res.headers.get('location'), 'confluo://connect/done?error=cancelled');
    assert.equal(h.db.prepare('SELECT COUNT(*) AS n FROM accounts').get().n, 0);
  } finally { await h.close(); }
});

test('callback exchange failure → ?error=failed and the log line contains no code or token', async () => {
  const h = await connectHarness();
  try {
    h.stubs.failures.instagram = true;
    const { location } = await h.login('instagram', h.newSession(), { code: 'SECRET-AUTH-CODE' });
    assert.equal(location, 'confluo://connect/done?error=failed');
    const logs = h.logs();
    assert.ok(!logs.includes('SECRET-AUTH-CODE'));
    assert.ok(!logs.includes('LEAKME'));
  } finally { await h.close(); }
});

test('callback success → handoff only; Location has neither session nor platform token', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const { location, status } = await h.login('instagram', token, { code: 'abc#_' });
    assert.equal(status, 302);
    assert.match(location, /^confluo:\/\/connect\/done\?handoff=[A-Za-z0-9_-]{43}$/);
    assert.ok(!location.includes(token));
    assert.ok(!location.includes('IG-LONG-LIVED-TOKEN'));
    assert.equal(h.stubs.calls.exchange[0].code, 'abc');
    const pending = h.db.prepare('SELECT handoff_hash, expires_at FROM pending_connections').get();
    assert.notEqual(pending.handoff_hash, h.handoffFrom(location));
    assert.equal(pending.expires_at, new Date(h.clock.now().getTime() + 2 * MIN).toISOString());
  } finally { await h.close(); }
});

test('mastodon exchange receives the stored PKCE verifier', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const start = await (await h.call('POST', '/api/connect/mastodon/start', { token })).json();
    const state = new URL(start.authorize_url).searchParams.get('state');
    const { code_verifier: verifier } = h.db.prepare('SELECT code_verifier FROM oauth_states WHERE state = :state').get({ state });
    await h.call('GET', `/oauth/mastodon/callback?code=c&state=${state}`);
    assert.equal(h.stubs.calls.exchange[0].codeVerifier, verifier);
  } finally { await h.close(); }
});

test('complete with the wrong session, twice, or late → 400 invalid_handoff', async () => {
  const h = await connectHarness();
  try {
    const mine = h.newSession();
    const other = h.newSession();
    const { location } = await h.login('mastodon', mine);
    const handoff = h.handoffFrom(location);

    const wrong = await h.call('POST', '/api/connect/complete', { token: other, body: { handoff } });
    assert.equal(wrong.status, 400);
    assert.equal((await wrong.json()).error.code, 'invalid_handoff');

    assert.equal((await h.call('POST', '/api/connect/complete', { token: mine, body: { handoff } })).status, 200);
    assert.equal((await h.call('POST', '/api/connect/complete', { token: mine, body: { handoff } })).status, 400);

    const late = await h.login('instagram', mine);
    h.clock.advance(2 * MIN + 1000);
    const res = await h.call('POST', '/api/connect/complete', { token: mine, body: { handoff: h.handoffFrom(late.location) } });
    assert.equal(res.status, 400);
  } finally { await h.close(); }
});

test('complete creates account; GET /api/accounts lists it without access_token', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const { location } = await h.login('mastodon', token);
    const res = await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(location) } });
    const body = await res.json();
    assert.deepEqual(validate('ConnectCompleteResponse', body), []);
    assert.equal(body.replaced_previous, false);
    assert.equal(body.account.handle, '@confluo@mastodon.example.invalid');

    const list = await (await h.call('GET', '/api/accounts', { token })).json();
    assert.deepEqual(validate('AccountsResponse', list), []);
    assert.equal(list.accounts.length, 1);
    assert.ok(!JSON.stringify(list).includes('MASTODON-TOKEN'));
    const row = h.db.prepare('SELECT access_token, instance FROM accounts').get();
    assert.equal(row.access_token, 'MASTODON-TOKEN');
    assert.equal(row.instance, 'https://mastodon.example.invalid');
  } finally { await h.close(); }
});

function seedPosts(db, accountId, n) {
  for (let i = 0; i < n; i += 1) {
    db.prepare("INSERT INTO posts (account_id, platform, platform_post_id, author_id, author_handle, created_at, first_fetched_at, last_fetched_at) VALUES (:a, 'mastodon', :p, 'x', '@x', :t, :t, :t)")
      .run({ a: accountId, p: `p${i}`, t: '2026-12-01T09:00:00.000Z' });
  }
}

test('reconnect same platform_user_id keeps posts, updates token', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const first = await h.login('mastodon', token);
    await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(first.location) } });
    const { id } = h.db.prepare('SELECT id FROM accounts').get();
    seedPosts(h.db, id, 3);
    h.db.prepare("UPDATE accounts SET status = 'reauth_required'").run();

    const again = await h.login('mastodon', token);
    const body = await (await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(again.location) } })).json();
    assert.equal(body.replaced_previous, false);
    assert.equal(body.account.status, 'ok');
    assert.equal(h.db.prepare('SELECT COUNT(*) AS n FROM posts').get().n, 3);
    assert.equal(h.db.prepare('SELECT id FROM accounts').get().id, id);
  } finally { await h.close(); }
});

test("reconnect different platform_user_id deletes old account's posts and media; replaced_previous:true", async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const first = await h.login('mastodon', token);
    await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(first.location) } });
    const { id } = h.db.prepare('SELECT id FROM accounts').get();
    seedPosts(h.db, id, 3);
    const postId = h.db.prepare('SELECT id FROM posts LIMIT 1').get().id;
    h.db.prepare("INSERT INTO media (post_id, position, type, url) VALUES (:p, 0, 'image', 'https://media.example.invalid/1.jpg')").run({ p: postId });

    h.stubs.profiles.mastodon = { platformUserId: 'm-2', handle: '@other@mastodon.example.invalid', displayName: 'Other', avatarUrl: null };
    const again = await h.login('mastodon', token);
    const body = await (await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(again.location) } })).json();
    assert.equal(body.replaced_previous, true);
    assert.equal(body.account.handle, '@other@mastodon.example.invalid');
    assert.equal(h.db.prepare('SELECT COUNT(*) AS n FROM posts').get().n, 0);
    assert.equal(h.db.prepare('SELECT COUNT(*) AS n FROM media').get().n, 0);
  } finally { await h.close(); }
});

test('DELETE /api/accounts/mastodon calls revokeToken and deletes the row; not connected → 404', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const { location } = await h.login('mastodon', token);
    await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(location) } });
    const res = await h.call('DELETE', '/api/accounts/mastodon', { token });
    assert.equal(res.status, 204);
    assert.equal(h.stubs.calls.revokeToken.length, 1);
    assert.equal(h.stubs.calls.revokeToken[0].token, 'MASTODON-TOKEN');
    assert.equal(h.stubs.calls.revokeToken[0].clientSecret, 'm-secret');
    assert.equal(h.db.prepare('SELECT COUNT(*) AS n FROM accounts').get().n, 0);

    const again = await h.call('DELETE', '/api/accounts/mastodon', { token });
    assert.equal(again.status, 404);
    assert.equal((await again.json()).error.code, 'not_connected');
    assert.equal((await h.call('DELETE', '/api/accounts/myspace', { token })).status, 404);
  } finally { await h.close(); }
});

test('mastodon app registered once per (instance, redirect_uri)', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    await h.call('POST', '/api/connect/mastodon/start', { token });
    await h.call('POST', '/api/connect/mastodon/start', { token });
    assert.equal(h.stubs.calls.registerApp, 1);
    const row = h.db.prepare('SELECT redirect_uri, scopes FROM mastodon_apps').get();
    assert.equal(row.redirect_uri, 'https://confluo.example.invalid/oauth/mastodon/callback');
    assert.equal(row.scopes, 'read:statuses profile');
  } finally { await h.close(); }
});
