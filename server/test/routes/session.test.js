import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { queryFeed } from '../../src/db/postsRepo.js';
import { makePost, stubSource, testApp } from '../helpers/testApp.js';

test('POST /api/session returns a token that /api/me accepts', async () => {
  const { app } = await testApp();
  const created = await request(app).post('/api/session');
  assert.equal(created.status, 201);
  const me = await request(app).get('/api/me').set('Authorization', `Bearer ${created.body.token}`);
  assert.equal(me.status, 200);
  assert.deepEqual(me.body, { accounts: [] });
});

test('requests without a valid token get 401 JSON', async () => {
  const { app } = await testApp();
  for (const [method, path] of [['get', '/api/me'], ['delete', '/api/accounts/twitch'], ['post', '/api/feed/refresh'], ['get', '/api/feed']]) {
    for (const header of ['', 'Bearer nope', 'Basic abc']) {
      const res = await request(app)[method](path).set('Authorization', header);
      assert.equal(res.status, 401, `${method} ${path} "${header}"`);
      assert.deepEqual(res.body, { error: 'Not signed in.' });
    }
  }
});

test('/api/me lists platform and username only, never tokens', async () => {
  const t = await testApp();
  t.link('twitch', { refreshToken: 'SECRET-R' });
  const res = await t.call('get', '/api/me');
  assert.deepEqual(res.body, { accounts: [{ platform: 'twitch', username: 'twitch-user' }] });
});

test('DELETE /api/accounts/:platform unlinks it and removes its posts', async () => {
  const t = await testApp({ sources: { twitch: stubSource('twitch', [makePost('twitch', '1')]) } });
  t.link('twitch');
  await t.call('post', '/api/feed/refresh');
  assert.equal(queryFeed(t.db, t.userId).length, 1);
  assert.equal((await t.call('delete', '/api/accounts/twitch')).status, 204);
  assert.deepEqual((await t.call('get', '/api/me')).body, { accounts: [] });
  assert.equal(queryFeed(t.db, t.userId).length, 0);
});

test('DELETE with an unknown platform → 404', async () => {
  const t = await testApp();
  for (const p of ['instagram', 'constructor', '__proto__']) {
    assert.equal((await t.call('delete', `/api/accounts/${p}`)).status, 404, p);
  }
});
