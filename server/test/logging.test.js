import { test } from 'node:test';
import assert from 'node:assert/strict';
import { redact, sanitizeUrl, createLogger } from '../src/logging.js';

test('redact hides sensitive keys deeply', () => {
  assert.deepEqual(
    redact({ access_token: 'a', nested: { client_secret: 'b' }, ok: 1 }),
    { access_token: '[redacted]', nested: { client_secret: '[redacted]' }, ok: 1 },
  );
});

test('redact covers code, state, handoff, authorization and password keys', () => {
  const out = redact({ code: 'c', state: 's', handoff: 'h', Authorization: 'Bearer x', password: 'p', list: [{ token: 't' }] });
  assert.deepEqual(out, {
    code: '[redacted]', state: '[redacted]', handoff: '[redacted]',
    Authorization: '[redacted]', password: '[redacted]', list: [{ token: '[redacted]' }],
  });
});

test('redact strips query strings from URL-looking strings', () => {
  assert.deepEqual(redact({ url: 'https://h/p?access_token=x' }), { url: 'https://h/p' });
});

test('sanitizeUrl keeps origin and path only', () => {
  assert.equal(sanitizeUrl('https://h/p?access_token=x#y'), 'https://h/p');
});

test('logger writes redacted JSON lines and respects level', () => {
  const lines = [];
  const logger = createLogger({ level: 'info', sink: (l) => lines.push(l) });
  logger.debug('hidden');
  logger.info('hello', { token: 'secret-value' });
  assert.equal(lines.length, 1);
  const entry = JSON.parse(lines[0]);
  assert.equal(entry.level, 'info');
  assert.equal(entry.msg, 'hello');
  assert.equal(entry.token, '[redacted]');
  assert.ok(!lines[0].includes('secret-value'));
});

test('redact scrubs secrets embedded in free text and error messages', () => {
  const out = redact({
    note: 'call https://graph.instagram.com/v27.0/me?access_token=IGAAsecret123 failed',
    error: new Error('db password=xyz token: abc123 Authorization: Bearer eyJhbGciOi.payload.sig'),
  });
  const text = JSON.stringify(out);
  for (const secret of ['IGAAsecret123', 'xyz', 'abc123', 'eyJhbGciOi']) assert.ok(!text.includes(secret), secret);
  assert.match(out.note, /https:\/\/graph\.instagram\.com\/v27\.0\/me/);
});

test('logger scrubs the message itself', () => {
  const lines = [];
  const logger = createLogger({ level: 'info', sink: (l) => lines.push(l) });
  logger.info('exchange failed for code=abc123def');
  assert.ok(!lines[0].includes('abc123def'));
});

test('redact strips userinfo from URLs', () => {
  assert.equal(redact('see https://user:pass@h.example/p?q=1 now'), 'see https://h.example/p now');
});

test('scrubbing pathological input is fast and bounded', () => {
  const evil = `${'a-'.repeat(50_000)}tokenX`;
  const started = performance.now();
  const out = redact({ note: evil });
  assert.ok(performance.now() - started < 200, 'scrub took too long');
  assert.ok(out.note.length <= 4096 + 20);
});

test('long free text is truncated with a marker', () => {
  const out = redact({ note: 'y'.repeat(10_000) });
  assert.ok(out.note.endsWith('…[truncated]'));
});
