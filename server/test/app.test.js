import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApp, createBaseApp, installErrorHandling } from '../src/index.js';
import { startTestServer, captureLogger } from './helpers.js';

async function withApp(app, fn) {
  const server = await startTestServer(app);
  try { await fn(server.baseUrl); } finally { await server.close(); }
}

test('GET /health returns ok', async () => {
  const { logger } = captureLogger();
  await withApp(createApp({ logger }), async (base) => {
    const res = await fetch(`${base}/health`);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { status: 'ok', version: '1.0.0' });
  });
});

test('unknown route returns JSON 404', async () => {
  const { logger } = captureLogger();
  await withApp(createApp({ logger }), async (base) => {
    const res = await fetch(`${base}/nope`);
    assert.equal(res.status, 404);
    assert.deepEqual(await res.json(), { error: { code: 'not_found', message: 'Not found' } });
  });
});

test('x-powered-by header absent', async () => {
  const { logger } = captureLogger();
  await withApp(createApp({ logger }), async (base) => {
    const res = await fetch(`${base}/health`);
    assert.equal(res.headers.get('x-powered-by'), null);
  });
});

test('thrown Error becomes 500 without stack', async () => {
  const { logger, text } = captureLogger();
  const app = createBaseApp();
  app.get('/boom', () => { throw new Error('db password=xyz'); });
  installErrorHandling(app, { logger });
  await withApp(app, async (base) => {
    const res = await fetch(`${base}/boom`);
    assert.equal(res.status, 500);
    const body = await res.text();
    assert.deepEqual(JSON.parse(body), { error: { code: 'internal', message: 'Something went wrong' } });
    assert.ok(!body.includes('xyz'));
    assert.ok(!body.includes('at '));
  });
  assert.match(text(), /"level":"error"/);
});

test('JSON body over 100kB rejected with 413', async () => {
  const { logger } = captureLogger();
  const app = createBaseApp();
  app.post('/echo', (req, res) => res.json({ ok: true }));
  installErrorHandling(app, { logger });
  await withApp(app, async (base) => {
    const res = await fetch(`${base}/echo`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ big: 'x'.repeat(120 * 1024) }),
    });
    assert.equal(res.status, 413);
    assert.equal((await res.json()).error.code, 'payload_too_large');
  });
});

test('malformed JSON body rejected with 400', async () => {
  const { logger } = captureLogger();
  const app = createBaseApp();
  app.post('/echo', (req, res) => res.json({ ok: true }));
  installErrorHandling(app, { logger });
  await withApp(app, async (base) => {
    const res = await fetch(`${base}/echo`, {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: '{bad',
    });
    assert.equal(res.status, 400);
    assert.equal((await res.json()).error.code, 'invalid_json');
  });
});
