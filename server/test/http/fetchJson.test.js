import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fetchJson, ApiError } from '../../src/http/fetchJson.js';
import { fakeFetch } from '../helpers/fakeFetch.js';

test('returns parsed JSON on 200', async () => {
  const f = fakeFetch({ 'https://api.x/': { body: { data: [1, 2] } } });
  assert.deepEqual(await fetchJson(f, 'https://api.x/items', { platform: 'twitch' }), { data: [1, 2] });
});

test('sends method, plain-object headers and body unchanged', async () => {
  const f = fakeFetch({ 'https://api.x/': { body: {} } });
  await fetchJson(f, 'https://api.x/t', {
    platform: 'twitch',
    method: 'POST',
    headers: { 'Client-Id': 'cid' },
    body: 'a=1&b=2',
  });
  const { init } = f.calls[0];
  assert.equal(init.method, 'POST');
  assert.equal(init.headers['Client-Id'], 'cid');
  assert.equal(init.headers.Accept, 'application/json');
  assert.equal(init.body, 'a=1&b=2');
  assert.ok(init.signal instanceof AbortSignal);
});

test('non-2xx becomes ApiError with status and body message', async () => {
  const f = fakeFetch({ 'https://api.x/': { status: 500, body: { meta: { msg: 'Server Error' } } } });
  await assert.rejects(
    fetchJson(f, 'https://api.x/y', { platform: 'tumblr' }),
    (e) => e instanceof ApiError && e.status === 500 && e.platform === 'tumblr' && /Server Error/.test(e.message),
  );
});

test('error message prefers message, then error_description, then meta.msg, then error', async () => {
  const cases = [
    [{ message: 'm', error_description: 'd', meta: { msg: 'x' }, error: 'e' }, 'm'],
    [{ error_description: 'd', meta: { msg: 'x' }, error: 'e' }, 'd'],
    [{ meta: { msg: 'x' }, error: 'e' }, 'x'],
    [{ error: 'e' }, 'e'],
  ];
  for (const [body, expected] of cases) {
    const f = fakeFetch({ 'https://api.x/': { status: 400, body } });
    await assert.rejects(fetchJson(f, 'https://api.x/', { platform: 'twitch' }), (e) => e.message === expected);
  }
});

test('non-JSON error body falls back to HTTP <status>', async () => {
  const f = fakeFetch({ 'https://api.x/': { status: 502, text: '<html>Bad gateway</html>' } });
  await assert.rejects(
    fetchJson(f, 'https://api.x/', { platform: 'tumblr' }),
    (e) => e instanceof ApiError && e.status === 502 && e.message === 'HTTP 502',
  );
});

test('network failure becomes ApiError status 0', async () => {
  await assert.rejects(
    fetchJson(fakeFetch({}), 'https://down/', { platform: 'twitch' }),
    (e) => e instanceof ApiError && e.status === 0 && /Could not reach twitch/.test(e.message),
  );
});

test('timeout becomes ApiError status 0', async () => {
  const slow = (url, init) =>
    new Promise((resolve, reject) => {
      init.signal.addEventListener('abort', () => reject(init.signal.reason));
    });
  await assert.rejects(
    fetchJson(slow, 'https://slow/', { platform: 'tumblr', timeoutMs: 20 }),
    (e) => e instanceof ApiError && e.status === 0,
  );
});

test('body that fails mid-download becomes ApiError status 0', async () => {
  const broken = async () =>
    new Response(
      new ReadableStream({
        start(c) {
          c.error(new TypeError('terminated'));
        },
      }),
      { status: 200 },
    );
  await assert.rejects(
    fetchJson(broken, 'https://flaky/', { platform: 'tumblr' }),
    (e) => e instanceof ApiError && e.status === 0 && /Could not reach tumblr/.test(e.message),
  );
});

test('ApiError keeps platform, status and name', () => {
  const e = new ApiError('tumblr', 500, 'boom');
  assert.equal(e.platform, 'tumblr');
  assert.equal(e.status, 500);
  assert.equal(e.message, 'boom');
  assert.equal(e.name, 'ApiError');
  assert.ok(e instanceof Error);
});
