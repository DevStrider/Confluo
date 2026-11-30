import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { httpRequest } from '../src/platforms/http.js';
import { UpstreamError, ERROR_CODES } from '../src/platforms/errors.js';

async function stub(handler) {
  let hits = 0;
  const seen = [];
  const server = http.createServer((req, res) => {
    hits += 1;
    let body = '';
    req.on('data', (c) => { body += c; });
    req.on('end', () => { seen.push({ method: req.method, url: req.url, headers: req.headers, body }); handler(req, res, hits); });
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const { port } = server.address();
  return {
    url: `http://127.0.0.1:${port}`,
    port,
    hits: () => hits,
    seen,
    close: () => new Promise((r) => { server.closeAllConnections(); server.close(r); }),
  };
}

test('ERROR_CODES has the documented codes', () => {
  assert.deepEqual(Object.keys(ERROR_CODES).sort(), [
    'account_changed', 'auth_expired', 'invalid_payload', 'network', 'partial', 'rate_limited', 'timeout', 'upstream_error',
  ]);
});

test('returns parsed JSON, bytes and latency', async () => {
  const body = JSON.stringify({ hello: 'wörld' });
  const s = await stub((req, res) => { res.setHeader('content-type', 'application/json'); res.end(body); });
  try {
    const r = await httpRequest({ url: `${s.url}/x?access_token=SECRET` });
    assert.equal(r.status, 200);
    assert.deepEqual(r.body, { hello: 'wörld' });
    assert.equal(r.bytes, Buffer.byteLength(body));
    assert.ok(r.latencyMs >= 0);
    assert.equal(r.attempts, 1);
    assert.equal(r.endpoint, `GET 127.0.0.1:${s.port}/x`);
  } finally { await s.close(); }
});

test('endpoint never includes query', async () => {
  const s = await stub((req, res) => res.end('{}'));
  try {
    const r = await httpRequest({ url: `${s.url}/a/b?access_token=SECRET#frag` });
    assert.ok(!r.endpoint.includes('SECRET'));
  } finally { await s.close(); }
});

test('times out and retries once then throws timeout', async () => {
  const s = await stub(() => { /* never respond */ });
  try {
    await assert.rejects(httpRequest({ url: `${s.url}/slow`, timeoutMs: 50, retries: 1, retryDelayMs: 10 }), (err) => {
      assert.ok(err instanceof UpstreamError);
      assert.equal(err.code, 'timeout');
      assert.equal(err.attempts, 2);
      assert.equal(err.status, undefined);
      return true;
    });
    assert.equal(s.hits(), 2);
  } finally { await s.close(); }
});

test('default is no retry', async () => {
  const s = await stub((req, res) => { res.statusCode = 503; res.end('{}'); });
  try {
    await assert.rejects(httpRequest({ url: `${s.url}/x` }), (err) => err.code === 'upstream_error' && err.status === 503);
    assert.equal(s.hits(), 1);
  } finally { await s.close(); }
});

test('5xx retried once then upstream_error', async () => {
  const s = await stub((req, res) => { res.statusCode = 502; res.end('bad gateway'); });
  try {
    await assert.rejects(httpRequest({ url: `${s.url}/x`, retries: 1, retryDelayMs: 10 }), (err) => {
      assert.equal(err.code, 'upstream_error');
      assert.equal(err.attempts, 2);
      return true;
    });
    assert.equal(s.hits(), 2);
  } finally { await s.close(); }
});

test('5xx then success returns the success with attempts 2', async () => {
  const s = await stub((req, res, n) => { res.statusCode = n === 1 ? 500 : 200; res.end('{"ok":true}'); });
  try {
    const r = await httpRequest({ url: `${s.url}/x`, retries: 1, retryDelayMs: 10 });
    assert.equal(r.status, 200);
    assert.equal(r.attempts, 2);
  } finally { await s.close(); }
});

test('deadline stops retries', async () => {
  const s = await stub(() => {});
  try {
    const deadline = new Date(Date.now() + 30);
    // Under heavy machine load the 30 ms attempt can abort before the stub even sees it,
    // so assert on attempts made (what the client did), and that the stub saw at most one.
    await assert.rejects(httpRequest({ url: `${s.url}/x`, retries: 1, retryDelayMs: 10, deadline }),
      (err) => err.code === 'timeout' && err.attempts === 1);
    assert.ok(s.hits() <= 1);
  } finally { await s.close(); }
});

test('expired deadline makes no request', async () => {
  const s = await stub((req, res) => res.end('{}'));
  try {
    await assert.rejects(httpRequest({ url: `${s.url}/x`, deadline: new Date(Date.now() - 1) }), (err) => err.code === 'timeout' && err.attempts === 0);
    assert.equal(s.hits(), 0);
  } finally { await s.close(); }
});

test('4xx returned without retry', async () => {
  const s = await stub((req, res) => { res.statusCode = 401; res.end('{"error":"The access token is invalid"}'); });
  try {
    const r = await httpRequest({ url: `${s.url}/x`, retries: 1, retryDelayMs: 10 });
    assert.equal(r.status, 401);
    assert.deepEqual(r.body, { error: 'The access token is invalid' });
    assert.equal(s.hits(), 1);
  } finally { await s.close(); }
});

test('network error classified', async () => {
  const s = await stub((req, res) => res.end());
  const { url } = s;
  await s.close();
  await assert.rejects(httpRequest({ url: `${url}/x` }), (err) => err.code === 'network' && err.attempts === 1);
});

test('form body is url-encoded and json body is JSON', async () => {
  const s = await stub((req, res) => res.end('{}'));
  try {
    await httpRequest({ method: 'POST', url: `${s.url}/f`, form: { a: '1', b: 'x y' } });
    await httpRequest({ method: 'POST', url: `${s.url}/j`, json: { a: 1 } });
    assert.equal(s.seen[0].headers['content-type'], 'application/x-www-form-urlencoded');
    assert.equal(s.seen[0].body, 'a=1&b=x+y');
    assert.equal(s.seen[1].headers['content-type'], 'application/json');
    assert.equal(s.seen[1].body, '{"a":1}');
  } finally { await s.close(); }
});

test('non-JSON body gives body null but counts bytes', async () => {
  const s = await stub((req, res) => res.end('<html>nope</html>'));
  try {
    const r = await httpRequest({ url: `${s.url}/x` });
    assert.equal(r.body, null);
    assert.equal(r.bytes, 17);
  } finally { await s.close(); }
});

test('responses over maxBytes are rejected as invalid_payload', async () => {
  const s = await stub((req, res) => res.end('x'.repeat(2048)));
  try {
    await assert.rejects(httpRequest({ url: `${s.url}/big`, maxBytes: 1024 }), (err) => err.code === 'invalid_payload' && err.attempts === 1);
  } finally { await s.close(); }
});

test('default response cap is 5 MB', async () => {
  const s = await stub((req, res) => res.end('x'.repeat(5 * 1024 * 1024 + 1)));
  try {
    await assert.rejects(httpRequest({ url: `${s.url}/big` }), (err) => err.code === 'invalid_payload');
  } finally { await s.close(); }
});
