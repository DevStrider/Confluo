// Read-only API routes: GET /feed, GET /authors and GET /diagnostics. The
// caller mounts this router under /api behind the session middleware, so there
// is no auth here. Every feed query parameter is validated before it reaches
// the database; anything unexpected is answered with 400 invalid_filter.
import express from 'express';
import { queryFeed, listAuthors, decodeCursor, invalidFilter } from '../services/feed.js';
import { getDiagnostics } from '../services/diagnostics.js';

const PLATFORMS = new Set(['instagram', 'mastodon']);
const TIME_ZONES = new Set([...Intl.supportedValuesOf('timeZone'), 'UTC']);
const FEED_PARAMS = new Set(['from', 'to', 'tz', 'platforms', 'authors', 'limit', 'cursor']);

/** 'YYYY-MM-DD' that names a real calendar day (rejects 2026-02-30). */
function parseDate(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) throw invalidFilter();
  const [year, month, day] = value.split('-').map(Number);
  // Keeps every derived bound a normal 4-digit ISO string (year 10000 would sort wrongly).
  if (year < 1970 || year > 2999) throw invalidFilter();
  const d = new Date(Date.UTC(year, month - 1, day));
  // Date.UTC rolls over (Feb 30 → Mar 2, month 13 → next January); a real date survives unchanged.
  if (d.getUTCFullYear() !== year || d.getUTCMonth() !== month - 1 || d.getUTCDate() !== day) throw invalidFilter();
  return value;
}

function parseLimit(value) {
  if (!/^\d{1,3}$/.test(value)) throw invalidFilter();
  const limit = Number(value);
  if (limit < 1 || limit > 100) throw invalidFilter();
  return limit;
}

function parseTimeZone(value) {
  if (!TIME_ZONES.has(value)) throw invalidFilter();
  return value;
}

/** CSV of known platform names, e.g. "instagram,mastodon". */
function parsePlatforms(value) {
  const list = value.split(',');
  if (!list.every((p) => PLATFORMS.has(p))) throw invalidFilter();
  return list;
}

/** CSV of "platform:author_id" with a known platform and a non-empty id. */
function parseAuthors(value) {
  const list = value.split(',');
  const valid = list.every((entry) => {
    const colon = entry.indexOf(':');
    return colon > 0 && PLATFORMS.has(entry.slice(0, colon)) && colon < entry.length - 1;
  });
  if (!valid) throw invalidFilter();
  return list;
}

/** req.query → queryFeed options. Repeated or unknown parameters are rejected too. */
export function parseFeedQuery(query) {
  for (const [key, value] of Object.entries(query)) {
    if (!FEED_PARAMS.has(key) || typeof value !== 'string') throw invalidFilter();
  }
  const options = {};
  if (query.from !== undefined) options.from = parseDate(query.from);
  if (query.to !== undefined) options.to = parseDate(query.to);
  if (query.tz !== undefined) options.tz = parseTimeZone(query.tz);
  if (query.platforms !== undefined) options.platforms = parsePlatforms(query.platforms);
  if (query.authors !== undefined) options.authors = parseAuthors(query.authors);
  if (query.limit !== undefined) options.limit = parseLimit(query.limit);
  if (query.cursor !== undefined) {
    decodeCursor(query.cursor); // throws invalid_filter; also catches an empty cursor
    options.cursor = query.cursor;
  }
  return options;
}

/** @param {{ db: import('node:sqlite').DatabaseSync, clock: { now(): Date } }} deps */
export function feedRouter({ db, clock }) {
  const router = express.Router();

  router.get('/feed', (req, res) => {
    const { posts, nextCursor } = queryFeed(db, parseFeedQuery(req.query));
    res.json({ posts, next_cursor: nextCursor });
  });

  router.get('/authors', (req, res) => {
    res.json({ authors: listAuthors(db) });
  });

  router.get('/diagnostics', (req, res) => {
    res.json(getDiagnostics(db, clock.now()));
  });

  return router;
}
