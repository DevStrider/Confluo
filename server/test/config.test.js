import { test } from 'node:test';
import assert from 'node:assert/strict';
import { loadConfig, ConfigError } from '../src/config.js';

const valid = {
  IG_APP_ID: '1234567890',
  IG_APP_SECRET: 'test-secret',
  MASTODON_INSTANCE: 'https://mastodon.social',
  PUBLIC_URL: 'https://confluo.example.invalid/',
  PORT: '3000',
  DB_PATH: './data/confluo.db',
  LOG_LEVEL: 'info',
};

test('loadConfig rejects missing keys', () => {
  assert.throws(() => loadConfig({}), (err) => {
    assert.ok(err instanceof ConfigError);
    assert.match(err.message, /IG_APP_ID/);
    assert.match(err.message, /PUBLIC_URL/);
    return true;
  });
});

test('loadConfig rejects non-https PUBLIC_URL', () => {
  assert.throws(() => loadConfig({ ...valid, PUBLIC_URL: 'http://x' }), ConfigError);
});

test('loadConfig rejects non-https MASTODON_INSTANCE', () => {
  assert.throws(() => loadConfig({ ...valid, MASTODON_INSTANCE: 'http://mastodon.social' }), ConfigError);
});

test('loadConfig parses valid env', () => {
  const config = loadConfig(valid);
  assert.equal(config.port, 3000);
  assert.equal(config.publicUrl, 'https://confluo.example.invalid');
  assert.equal(config.mastodonInstance, 'https://mastodon.social');
  assert.equal(config.igAppId, '1234567890');
  assert.equal(config.igAppSecret, 'test-secret');
  assert.equal(config.dbPath, './data/confluo.db');
  assert.equal(config.logLevel, 'info');
});

test('error message never contains secret values', () => {
  const env = { ...valid, IG_APP_SECRET: 's3cr3t' };
  delete env.PUBLIC_URL;
  assert.throws(() => loadConfig(env), (err) => {
    assert.ok(!err.message.includes('s3cr3t'));
    return true;
  });
});
