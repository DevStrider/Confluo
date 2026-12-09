import { test } from 'node:test';
import assert from 'node:assert/strict';
import { loadConfig } from '../src/config.js';

const full = {
  PORT: '3000',
  PUBLIC_BASE_URL: 'http://localhost:3000',
  APP_SCHEME: 'confluo',
  DB_PATH: ':memory:',
  TWITCH_CLIENT_ID: 'a',
  TWITCH_CLIENT_SECRET: 'b',
  TUMBLR_CLIENT_ID: 'c',
  TUMBLR_CLIENT_SECRET: 'd',
};

test('loads a full env', () => {
  const c = loadConfig(full);
  assert.equal(c.port, 3000);
  assert.equal(c.twitch.clientId, 'a');
  assert.equal(c.tumblr.clientSecret, 'd');
});

test('names every missing key', () => {
  const { TWITCH_CLIENT_SECRET, TUMBLR_CLIENT_ID, ...partial } = full;
  assert.throws(() => loadConfig(partial), /TWITCH_CLIENT_SECRET.*TUMBLR_CLIENT_ID/);
});

test('only this computer can connect, unless phone mode is on', () => {
  assert.equal(loadConfig(full).host, '127.0.0.1');
  assert.equal(loadConfig(full, ['--phone']).host, undefined); // every network
});
