import { test } from 'node:test';
import assert from 'node:assert/strict';
import { connectHarness } from './support/connect-harness.js';

test('no route ever puts a session token or platform token in Location or logs', async () => {
  const h = await connectHarness();
  try {
    const token = h.newSession();
    const locations = [];
    for (const platform of ['instagram', 'mastodon']) {
      const { location } = await h.login(platform, token);
      locations.push(location);
      await h.call('POST', '/api/connect/complete', { token, body: { handoff: h.handoffFrom(location) } });
    }
    await h.call('GET', '/api/accounts', { token });
    await h.call('DELETE', '/api/accounts/mastodon', { token });
    const everything = `${locations.join('\n')}\n${h.logs()}`;
    for (const secret of [token, 'IG-LONG-LIVED-TOKEN', 'short-ig-token', 'MASTODON-TOKEN', 'm-secret', 'ig-secret', 'auth-code-123']) {
      assert.ok(!everything.includes(secret), `leaked ${secret}`);
    }
  } finally { await h.close(); }
});

test('all /api routes except /api/pair require auth', async () => {
  const h = await connectHarness();
  try {
    const routes = [
      ['POST', '/api/session/logout'], ['GET', '/api/accounts'], ['POST', '/api/connect/mastodon/start'],
      ['POST', '/api/connect/complete'], ['DELETE', '/api/accounts/mastodon'], ['POST', '/api/refresh'],
      ['GET', '/api/feed'], ['GET', '/api/authors'], ['GET', '/api/diagnostics'], ['GET', '/api/anything-else'],
    ];
    for (const [method, path] of routes) {
      const res = await h.call(method, path);
      assert.equal(res.status, 401, `${method} ${path}`);
    }
    assert.notEqual((await h.call('POST', '/api/pair', { body: { code: 'x' } })).status, 401);
  } finally { await h.close(); }
});

test('error responses never include stack traces or upstream bodies', async () => {
  const h = await connectHarness();
  try {
    h.stubs.failures.mastodon = true;
    const token = h.newSession();
    const { location } = await h.login('mastodon', token);
    assert.equal(location, 'confluo://connect/done?error=failed');
    const res = await h.call('POST', '/api/connect/complete', { token, body: { handoff: 'nope' } });
    const text = await res.text();
    assert.ok(!/\bat \w+ \(|node_modules|SELECT|INSERT/.test(text), text);
  } finally { await h.close(); }
});
