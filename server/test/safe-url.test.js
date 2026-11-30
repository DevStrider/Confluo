import { test } from 'node:test';
import assert from 'node:assert/strict';
import { safeUrl } from '../src/platforms/safe-url.js';
import { normalizeMastodonStatus } from '../src/platforms/mastodon.js';
import { normalizeInstagramMedia } from '../src/platforms/instagram.js';

test('safeUrl keeps http(s) and drops every other scheme or junk', () => {
  assert.equal(safeUrl('https://media.example.invalid/a.jpg'), 'https://media.example.invalid/a.jpg');
  assert.equal(safeUrl('http://media.example.invalid/a.jpg'), 'http://media.example.invalid/a.jpg');
  for (const bad of ['javascript:alert(1)', 'JAVASCRIPT:alert(1)', 'data:text/html,x', 'file:///etc/passwd', 'confluo://connect/done', 'not a url', '', null, undefined, 42]) {
    assert.equal(safeUrl(bad), null, String(bad));
  }
});

test('mastodon normaliser drops non-http URLs from permalink, avatar and media', () => {
  const post = normalizeMastodonStatus({
    id: '1', created_at: '2026-12-01T10:00:00.000Z', content: '<p>x</p>', spoiler_text: '', sensitive: false,
    url: 'javascript:alert(1)', uri: 'javascript:alert(2)',
    account: { id: '2', acct: 'a', username: 'a', display_name: 'A', avatar_static: 'javascript:alert(3)' },
    media_attachments: [{ type: 'image', url: 'data:image/png;base64,AAA', preview_url: 'javascript:x', description: null }],
    reblog: null,
  }, { instanceHost: 'm.example.invalid' });
  assert.equal(post.permalink, null);
  assert.equal(post.authorAvatarUrl, null);
  assert.deepEqual(post.media, [{ type: 'image', url: null, previewUrl: null, altText: null }]);
});

test('instagram normaliser drops non-http URLs', () => {
  const post = normalizeInstagramMedia(
    { id: '1', media_type: 'VIDEO', media_url: 'javascript:x', thumbnail_url: 'file:///x', permalink: 'javascript:y', timestamp: '2026-12-01T10:00:00+0000' },
    { platformUserId: 'u', handle: 'h', displayName: null, avatarUrl: 'javascript:z' },
  );
  assert.equal(post.permalink, null);
  assert.equal(post.authorAvatarUrl, null);
  assert.deepEqual(post.media, [{ type: 'video', url: null, previewUrl: null, altText: null }]);
});
