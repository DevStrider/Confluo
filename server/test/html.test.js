// Tests for htmlToText: Mastodon's sanitised status HTML → plain text for the app.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { htmlToText } from '../src/platforms/html.js';

test('paragraphs become a blank line', () => {
  assert.equal(htmlToText('<p>a</p><p>b</p>'), 'a\n\nb');
});

test('<br> becomes a newline (with or without the self-closing slash)', () => {
  assert.equal(htmlToText('a<br>b'), 'a\nb');
  assert.equal(htmlToText('<p>a<br />b</p>'), 'a\nb');
});

test('invisible spans are dropped and ellipsis spans end with …', () => {
  const html = '<a><span class="invisible">https://</span><span class="ellipsis">example.com/lo</span><span class="invisible">ng</span></a>';
  assert.equal(htmlToText(html), 'example.com/lo…');
});

test('entities are decoded', () => {
  assert.equal(htmlToText('&amp;&lt;3'), '&<3');
  assert.equal(htmlToText('<p>&quot;hi&quot; &#39;there&#39; &#x1F44B;</p>'), '"hi" \'there\' 👋');
});

test('mentions and hashtags are kept as text', () => {
  const html = '<p><span class="h-card"><a href="https://social.example.invalid/@user_2" class="u-url mention">@<span>user_2</span></a></span> see <a href="https://social.example.invalid/tags/netw903" class="mention hashtag" rel="tag">#<span>netw903</span></a></p>';
  assert.equal(htmlToText(html), '@user_2 see #netw903');
});

test('htmlToText keeps Arabic and emoji', () => {
  assert.equal(htmlToText('<p>مرحبا 👋 #جامعة</p>'), 'مرحبا 👋 #جامعة');
  const linked = '<p>مرحبا 👋 <a href="https://mastodon.social/tags/جامعة" class="mention hashtag" rel="tag">#<span>جامعة</span></a></p>';
  assert.equal(htmlToText(linked), 'مرحبا 👋 #جامعة');
});

test('a 5000-character post is preserved in full', () => {
  const body = 'نص طويل جدا 👋 '.repeat(400).slice(0, 5000);
  const out = htmlToText(`<p>${body}</p>`);
  assert.equal(out, body.trim());
  assert.ok(out.length >= 4999);
});

test('surrounding whitespace is trimmed and empty input gives an empty string', () => {
  assert.equal(htmlToText('  <p> hi </p>  '), 'hi');
  assert.equal(htmlToText(''), '');
  assert.equal(htmlToText(null), '');
});

test('list items go on their own lines', () => {
  assert.equal(htmlToText('<p>Todo:</p><ul><li>one</li><li>two</li></ul>'), 'Todo:\n\none\ntwo');
});
