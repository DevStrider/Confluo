import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { randomToken, sha256, pkcePair, newPairingCode, normalizePairingCode } from '../src/security/tokens.js';

test('randomToken(32) has length 43 and no padding', () => {
  const t = randomToken(32);
  assert.equal(t.length, 43);
  assert.match(t, /^[A-Za-z0-9_-]+$/);
  assert.notEqual(randomToken(), randomToken());
});

test('sha256 is lowercase hex', () => {
  assert.equal(sha256('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
});

test('pkcePair challenge is base64url(sha256(verifier))', () => {
  const { verifier, challenge } = pkcePair();
  assert.ok(verifier.length >= 43 && verifier.length <= 128);
  assert.equal(challenge, createHash('sha256').update(verifier).digest('base64url'));
});

test('newPairingCode is XXXX-XXXX Crockford base32', () => {
  for (let i = 0; i < 50; i += 1) assert.match(newPairingCode(), /^[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$/);
});

test('normalizePairingCode uppercases, strips separators and maps look-alikes', () => {
  assert.equal(normalizePairingCode('7kq4-mz2d'), '7KQ4MZ2D');
  assert.equal(normalizePairingCode(' 7kq4 mz2d '), '7KQ4MZ2D');
  assert.equal(normalizePairingCode('oiLl-0000'), '01110000');
});
