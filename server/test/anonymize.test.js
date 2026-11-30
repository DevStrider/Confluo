import { test } from 'node:test';
import assert from 'node:assert/strict';
import { anonymizeFixture } from '../scripts/anonymize-fixture.js';

const instagramRaw = {
  data: [
    {
      id: '17912345678901234', caption: 'Graduation day with Laila at the GUC campus', media_type: 'CAROUSEL_ALBUM',
      media_url: 'https://scontent-cai1-1.cdninstagram.com/v/t51.29350-15/123_n.jpg?stp=dst&_nc_ht=abc&oh=SIGNATURE',
      permalink: 'https://www.instagram.com/p/C1aBcDeFgHi/', timestamp: '2026-11-28T18:04:11+0000', username: 'ahmed.real.name',
      children: { data: [
        { id: '17998765432109876', media_type: 'IMAGE', media_url: 'https://scontent.cdninstagram.com/a.jpg?oh=1' },
        { id: '17911111111111111', media_type: 'VIDEO', thumbnail_url: 'https://scontent.cdninstagram.com/t.jpg?oh=2' },
      ] },
    },
    { id: '17912345678901234', media_type: 'VIDEO', timestamp: '2026-11-27T10:00:00+0000', username: 'ahmed.real.name' },
  ],
  paging: { cursors: { before: 'QVFIUmxyZA', after: 'QVFIUkZAx' }, next: 'https://graph.instagram.com/v27.0/1784/media?access_token=IGAAxyz&after=QVFIUkZAx' },
};

const mastodonRaw = [
  {
    id: '113500000000000001', created_at: '2026-11-29T09:00:00.000Z', sensitive: true, spoiler_text: 'Exam results',
    content: '<p>Passed NETW903 with <a href="https://mastodon.social/tags/guc" class="mention hashtag">#<span>guc</span></a> friends</p>',
    url: 'https://mastodon.social/@mona_private/113500000000000001',
    account: { id: '109876543210', username: 'mona_private', acct: 'mona_private', display_name: 'Mona Private',
      avatar_static: 'https://files.mastodon.social/accounts/avatars/109/876/543/original/abc.png', note: '<p>Cairo based</p>' },
    media_attachments: [{ id: '113500000000000099', type: 'video', url: 'https://files.mastodon.social/media_attachments/files/1/v.mp4',
      preview_url: 'https://files.mastodon.social/media_attachments/files/1/p.png', description: 'Me at the beach', meta: { original: { width: 1080 } } }],
    reblog: null,
  },
];

const allStrings = (v) => (typeof v === 'string' ? [v] : v && typeof v === 'object' ? Object.values(v).flatMap(allStrings) : []);
const shape = (v) => (Array.isArray(v) ? v.map(shape) : v && typeof v === 'object'
  ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, shape(x)])) : v === null ? null : typeof v);

test('anonymised output has the same key paths and types as the input', () => {
  assert.deepEqual(shape(anonymizeFixture(instagramRaw, 'instagram')), shape(instagramRaw));
  assert.deepEqual(shape(anonymizeFixture(mastodonRaw, 'mastodon')), shape(mastodonRaw));
});

test('no original id, username, caption word or CDN host survives', () => {
  const text = JSON.stringify([anonymizeFixture(instagramRaw, 'instagram'), anonymizeFixture(mastodonRaw, 'mastodon')]);
  for (const leak of ['17912345678901234', '109876543210', 'ahmed.real.name', 'mona_private', 'Mona Private', 'Laila', 'Graduation',
    'NETW903', 'Exam results', 'beach', 'Cairo', 'cdninstagram.com', 'files.mastodon.social', 'C1aBcDeFgHi', 'IGAAxyz', 'SIGNATURE', 'QVFIUkZAx']) {
    assert.ok(!text.includes(leak), `leaked: ${leak}`);
  }
});

test('same id maps to same fake id, and fakes keep length and digits', () => {
  const out = anonymizeFixture(instagramRaw, 'instagram');
  assert.equal(out.data[0].id, out.data[1].id);
  assert.match(out.data[0].id, /^\d{17}$/);
  assert.notEqual(out.data[0].children.data[0].id, out.data[0].id);
});

test('missing media_url stays missing and structural values are kept', () => {
  const ig = anonymizeFixture(instagramRaw, 'instagram');
  assert.ok(!('media_url' in ig.data[1]));
  assert.equal(ig.data[0].media_type, 'CAROUSEL_ALBUM');
  assert.equal(ig.data[0].timestamp, '2026-11-28T18:04:11+0000');
  const m = anonymizeFixture(mastodonRaw, 'mastodon');
  assert.equal(m[0].sensitive, true);
  assert.equal(m[0].media_attachments[0].type, 'video');
  assert.equal(m[0].created_at, '2026-11-29T09:00:00.000Z');
  assert.equal(m[0].reblog, null);
  assert.equal(m[0].media_attachments[0].meta.original.width, 1080);
});

test('URLs become example.invalid with the original file extension; HTML keeps its tags', () => {
  const m = anonymizeFixture(mastodonRaw, 'mastodon');
  assert.match(m[0].media_attachments[0].url, /^https:\/\/media\.example\.invalid\/[a-z_]+\/\d+\.mp4$/);
  assert.match(m[0].content, /^<p>[^<]*<a href="https:\/\/media\.example\.invalid\/[^"]+" class="mention hashtag">[^<]*<span>[^<]*<\/span><\/a>[^<]*<\/p>$/);
  assert.match(m[0].account.acct, /^user_\d+$/);
  assert.match(m[0].account.display_name, /^User \d+$/);
});
