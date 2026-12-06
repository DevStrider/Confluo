import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { testApp } from './helpers/testApp.js';

test('GET /health', async () => {
  const res = await request((await testApp()).app).get('/health');
  assert.equal(res.status, 200);
  assert.deepEqual(res.body, { ok: true });
});

test('unknown paths and broken request bodies get JSON errors, not HTML or 500', async () => {
  const { app } = await testApp();
  const missing = await request(app).get('/nope');
  assert.equal(missing.status, 404);
  assert.deepEqual(missing.body, { error: 'Not found.' });
  const broken = await request(app).post('/api/session').set('Content-Type', 'application/json').send('{oops');
  assert.equal(broken.status, 400);
  assert.deepEqual(broken.body, { error: 'Bad request.' });
});
