import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createStateStore } from '../../src/auth/stateStore.js';

test('state is single use', () => {
  const store = createStateStore();
  const state = store.issue({ userId: 7, platform: 'twitch' });
  assert.match(state, /^[0-9a-f]{32,}$/);
  assert.deepEqual(store.consume(state), { userId: 7, platform: 'twitch' });
  assert.equal(store.consume(state), null);
});

test('expired state returns null', () => {
  let t = 0;
  const store = createStateStore({ ttlMs: 1000, now: () => t });
  const state = store.issue({ userId: 1, platform: 'tumblr' });
  t = 1001;
  assert.equal(store.consume(state), null);
});

test('unknown or missing state returns null; states differ', () => {
  const store = createStateStore();
  assert.equal(store.consume('nope'), null);
  assert.equal(store.consume(undefined), null);
  assert.notEqual(store.issue({ userId: 1, platform: 'twitch' }), store.issue({ userId: 1, platform: 'twitch' }));
});
