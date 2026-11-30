// Turns a real Instagram/Mastodon API response into a committable test fixture.
// Keeps the JSON structure, field presence and value types; replaces every
// identifier, name, piece of text and URL with consistent fake values.
// Only a small allowlist of structural values (timestamps, enums) is kept as-is.

const KEEP = new Set([
  'created_at', 'timestamp', 'edited_at', 'media_type', 'type', 'visibility', 'language', 'account_type',
  'media_product_type', 'token_type', 'scope', 'scopes', 'permissions', 'code_challenge_methods_supported', 'scopes_supported',
]);
const SECRET_KEY = /token|secret|^code$|^handoff$/i;
const ID_KEY = /(^|_)id$|^ig_id$|^shortcode$/i;
const HANDLE_KEY = /^(username|acct)$/i;
const NAME_KEY = /^(display_name|name)$/i;
const FILLER = 'lorem ipsum dolor sit amet consectetur adipiscing elit sed do eiusmod tempor incididunt ut labore ';

function filler(length) {
  if (length === 0) return '';
  return FILLER.repeat(Math.ceil(length / FILLER.length)).slice(0, Math.max(1, length));
}

export function anonymizeFixture(value, platform) {
  const ids = new Map();
  const people = new Map();
  const urls = new Map();

  const fakeId = (original) => {
    const key = String(original);
    if (!ids.has(key)) {
      const n = String(ids.size + 1);
      const fake = /^\d+$/.test(key) ? `1${n.padStart(Math.max(key.length - 1, n.length), '0')}` : `x${n.padStart(Math.max(key.length - 1, n.length), '0')}`;
      ids.set(key, fake);
    }
    return ids.get(key);
  };
  const person = (original) => {
    const local = String(original).split('@')[0];
    if (!people.has(local)) people.set(local, people.size + 1);
    return people.get(local);
  };
  const fakeUrl = (kind, original) => {
    if (!urls.has(original)) urls.set(original, urls.size + 1);
    let ext = '';
    try { ext = (new URL(original).pathname.match(/\.([a-z0-9]{2,4})$/i) ?? [''])[0]; } catch { /* not a URL */ }
    return `https://media.example.invalid/${kind.replace(/[^a-z_]/gi, '').toLowerCase() || 'url'}/${urls.get(original)}${ext}`;
  };
  const html = (str) => str
    .replace(/href="([^"]*)"/g, (_m, u) => `href="${fakeUrl('link', u)}"`)
    .replace(/(^|>)([^<]+)(?=<|$)/g, (_m, open, text) => `${open}${filler(text.length)}`);

  const walk = (v, key = '') => {
    if (Array.isArray(v)) return v.map((item) => walk(item, key));
    if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, walk(x, k)]));
    if (v === null || typeof v === 'boolean') return v;
    if (typeof v === 'number') return ID_KEY.test(key) ? Number(fakeId(v)) : v;
    if (KEEP.has(key)) return v;
    if (SECRET_KEY.test(key)) return 'REDACTED';
    if (ID_KEY.test(key)) return fakeId(v);
    if (HANDLE_KEY.test(key)) {
      const n = person(v);
      return v.includes('@') ? `user_${n}@remote.example.invalid` : `user_${n}`;
    }
    if (NAME_KEY.test(key)) return `User ${person(v)}`;
    if (/^https?:\/\//i.test(v)) return fakeUrl(key, v);
    if (/<[a-z][^>]*>/i.test(v)) return html(v);
    return filler(v.length);
  };
  void platform; // same rules for both platforms; kept for clarity at call sites
  return walk(value);
}
