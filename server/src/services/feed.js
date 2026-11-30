// The feed and authors queries behind GET /api/feed and GET /api/authors.
// Filters are bound as parameters (lists as JSON arrays read with json_each),
// so no SQL is built from strings. Paging uses a keyset cursor on
// (created_at, id): equal timestamps are never skipped or repeated, and new
// posts arriving between pages do not shift the next page.
import { ApiError } from '../errors.js';

const DEFAULT_LIMIT = 30;

// One statement for every filter combination: a NULL parameter switches its
// filter off. The JOIN on accounts hides posts of disconnected accounts.
const FEED_SQL = `
  SELECT p.* FROM posts p JOIN accounts a ON a.id = p.account_id
  WHERE (:from IS NULL OR p.created_at >= :from)
    AND (:to_exclusive IS NULL OR p.created_at < :to_exclusive)
    AND (:platforms IS NULL OR p.platform IN (SELECT value FROM json_each(:platforms)))
    AND (:authors IS NULL OR (p.platform || ':' || p.author_id) IN (SELECT value FROM json_each(:authors)))
    AND (:c_created IS NULL OR p.created_at < :c_created OR (p.created_at = :c_created AND p.id < :c_id))
  ORDER BY p.created_at DESC, p.id DESC
  LIMIT :limit_plus_one`;

const MEDIA_SQL = `
  SELECT post_id, type, url, preview_url, alt_text FROM media
  WHERE post_id IN (SELECT value FROM json_each(:ids))
  ORDER BY post_id, position`;

// Bare columns next to MAX() come from the row holding the maximum (an SQLite
// rule), so each author shows the handle, name and avatar of their newest post.
const AUTHORS_SQL = `
  SELECT p.platform, p.author_id, p.author_handle, p.author_name, p.author_avatar_url,
         COUNT(*) AS post_count, MAX(p.created_at) AS newest
  FROM posts p JOIN accounts a ON a.id = p.account_id
  GROUP BY p.platform, p.author_id
  ORDER BY post_count DESC, p.author_handle`;

// ---- cursor -------------------------------------------------------------------

const ISO_UTC = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

export function invalidFilter() {
  return new ApiError(400, 'invalid_filter', 'Invalid feed filter.');
}

/** Opaque to the app: base64url of {"c": created_at, "i": post id}. */
export function encodeCursor({ createdAt, id }) {
  return Buffer.from(JSON.stringify({ c: createdAt, i: Number(id) })).toString('base64url');
}

/** Inverse of encodeCursor. Anything that is not a cursor we made → 400 invalid_filter. */
export function decodeCursor(s) {
  if (typeof s !== 'string' || !/^[A-Za-z0-9_-]+$/.test(s)) throw invalidFilter();
  let value;
  try {
    value = JSON.parse(Buffer.from(s, 'base64url').toString('utf8'));
  } catch {
    throw invalidFilter();
  }
  const valid = value !== null && typeof value === 'object'
    && typeof value.c === 'string' && ISO_UTC.test(value.c)
    && Number.isSafeInteger(value.i) && value.i > 0;
  if (!valid) throw invalidFilter();
  return { createdAt: value.c, id: value.i };
}

// ---- time zones -------------------------------------------------------------------

/** The wall-clock fields of `instant` as seen in time zone `tz`. */
function wallClock(instant, tz) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: tz, hourCycle: 'h23',
    year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit',
  }).formatToParts(instant);
  const get = (type) => Number(parts.find((p) => p.type === type).value);
  return { year: get('year'), month: get('month'), day: get('day'), hour: get('hour'), minute: get('minute'), second: get('second') };
}

/** How far `tz` is ahead of UTC at `instant`, in ms (Cairo in December: +2 h). */
function zoneOffsetMs(instant, tz) {
  const w = wallClock(instant, tz);
  const wallAsUtc = Date.UTC(w.year, w.month - 1, w.day, w.hour, w.minute, w.second);
  return wallAsUtc - Math.floor(instant.getTime() / 1000) * 1000;
}

function localDate(instant, tz) {
  const w = wallClock(instant, tz);
  return `${w.year}-${String(w.month).padStart(2, '0')}-${String(w.day).padStart(2, '0')}`;
}

/**
 * The UTC instant at which `date` (YYYY-MM-DD) begins in `tz`.
 * Guess: midnight minus the zone's offset at UTC midnight of that date. If a
 * DST change lies in between, the offset at the guess differs, so we also try
 * midnight minus that second offset. The answer is the earliest candidate
 * that already falls on `date` locally (on days where midnight is skipped,
 * that is the moment the clocks jump).
 */
export function zonedDayStartUtc(date, tz) {
  const midnightAsUtc = new Date(`${date}T00:00:00.000Z`);
  const first = new Date(midnightAsUtc.getTime() - zoneOffsetMs(midnightAsUtc, tz));
  const second = new Date(midnightAsUtc.getTime() - zoneOffsetMs(first, tz));
  const onDate = [first, second]
    .filter((t) => localDate(t, tz) === date)
    .sort((a, b) => a - b);
  return (onDate[0] ?? first).toISOString();
}

/** 'YYYY-MM-DD' of the next calendar day. */
function nextDay(date) {
  const d = new Date(`${date}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() + 1);
  return d.toISOString().slice(0, 10);
}

// ---- feed ------------------------------------------------------------------------

/** The parameters FEED_SQL expects, exactly (node:sqlite rejects unknown ones). */
function feedParams({ from, to, tz, platforms, authors, limit, cursor }) {
  const after = cursor ? decodeCursor(cursor) : null;
  return {
    from: from ? zonedDayStartUtc(from, tz) : null,
    to_exclusive: to ? zonedDayStartUtc(nextDay(to), tz) : null,
    platforms: platforms == null ? null : JSON.stringify(platforms),
    authors: authors == null ? null : JSON.stringify(authors),
    c_created: after ? after.createdAt : null,
    c_id: after ? after.id : null,
    limit_plus_one: limit + 1,
  };
}

/** Media of the given posts, grouped by post id, in carousel order. */
function mediaByPost(db, postIds) {
  const byPost = new Map(postIds.map((id) => [id, []]));
  if (postIds.length === 0) return byPost;
  for (const m of db.prepare(MEDIA_SQL).all({ ids: JSON.stringify(postIds) })) {
    byPost.get(m.post_id).push({ type: m.type, url: m.url, preview_url: m.preview_url, alt_text: m.alt_text });
  }
  return byPost;
}

/** A posts row → the API.md Post shape (IDs as strings, NULLs kept as null). */
function toPost(row, media) {
  return {
    id: String(row.id),
    platform: row.platform,
    platform_post_id: row.platform_post_id,
    author: { id: row.author_id, handle: row.author_handle, name: row.author_name, avatar_url: row.author_avatar_url },
    text: row.content_text,
    content_warning: row.content_warning,
    sensitive: row.is_sensitive === 1,
    boosted_by: row.boosted_by,
    permalink: row.permalink,
    created_at: row.created_at,
    edited_at: row.edited_at,
    media,
  };
}

/**
 * One page of the feed, newest first. `from`/`to` are inclusive local dates in
 * `tz`. We ask for limit + 1 rows: if the extra row exists, there is a next
 * page, and the cursor points at the last row we return.
 */
export function queryFeed(db, { from, to, tz = 'UTC', platforms, authors, limit = DEFAULT_LIMIT, cursor } = {}) {
  const rows = db.prepare(FEED_SQL).all(feedParams({ from, to, tz, platforms, authors, limit, cursor }));
  const hasMore = rows.length > limit;
  const pageRows = hasMore ? rows.slice(0, limit) : rows;
  const media = mediaByPost(db, pageRows.map((r) => r.id));
  const last = pageRows.at(-1);
  return {
    posts: pageRows.map((r) => toPost(r, media.get(r.id))),
    nextCursor: hasMore ? encodeCursor({ createdAt: last.created_at, id: last.id }) : null,
  };
}

// ---- authors ----------------------------------------------------------------------

/** Distinct authors of stored posts (connected accounts only), for the filter picker. */
export function listAuthors(db) {
  return db.prepare(AUTHORS_SQL).all().map((r) => ({
    platform: r.platform,
    author_id: r.author_id,
    handle: r.author_handle,
    name: r.author_name,
    avatar_url: r.author_avatar_url,
    post_count: r.post_count,
  }));
}
