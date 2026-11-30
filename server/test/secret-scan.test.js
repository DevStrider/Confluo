import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { readFileSync, readdirSync, statSync, existsSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { findSecrets } from '../src/security/secret-scan.js';

const serverDir = join(dirname(fileURLToPath(import.meta.url)), '..');
const repoDir = join(serverDir, '..');
const walk = (dir) => (existsSync(dir) ? readdirSync(dir).flatMap((n) => {
  const p = join(dir, n);
  return statSync(p).isDirectory() ? walk(p) : [p];
}) : []);

test('flags a realistic IG token', () => {
  const token = `IGAA${randomBytes(120).toString('base64url')}`;
  assert.equal(findSecrets(`{"x":"${token}"}`).length, 1);
});

test('flags a 40-char access_token value', () => {
  assert.equal(findSecrets(`{"access_token": "${randomBytes(30).toString('base64url')}"}`).length, 1);
  assert.equal(findSecrets(`{"session_token":"${randomBytes(32).toString('base64url')}"}`).length, 1);
});

test('flags a bearer token', () => {
  assert.equal(findSecrets(`Authorization: Bearer ${randomBytes(30).toString('base64url')}`).length, 1);
});

test('passes REDACTED, example and test- placeholders', () => {
  const text = '{"access_token":"REDACTED","client_secret":"test-secret-value-123456","session_token":"example-session-token-abcdefgh",'
    + '"code":"<redacted>","url":"https://media.example.invalid/x.jpg"} Authorization: Bearer <session_token>';
  assert.deepEqual(findSecrets(text), []);
});

test('committed fixtures and docs contain no secrets', () => {
  const files = [...walk(join(serverDir, 'test', 'fixtures')), ...walk(join(repoDir, 'docs')), join(serverDir, '.env.example')]
    .filter((f) => /\.(json|md|example)$/.test(f));
  const found = files.flatMap((f) => findSecrets(readFileSync(f, 'utf8')).map((s) => `${f}: ${s.reason}`));
  assert.deepEqual(found, []);
});

test('snake_case error codes under a "code" key are not secrets', () => {
  assert.deepEqual(findSecrets('{"code":"refresh_cooldown"} {"code": "account_changed_long_name"}'), []);
});
