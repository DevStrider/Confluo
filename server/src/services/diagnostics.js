// Builds GET /api/diagnostics from what the server actually recorded: the
// sync_runs rows written during refreshes, the accounts table, COUNT(*) over
// posts, and the database settings read back by dbInfo. Nothing is hard-coded,
// and a NULL column (not measured / no response) stays null in the JSON.
import { dbInfo } from '../db/db.js';

const PLATFORMS = ['instagram', 'mastodon'];
const RECENT_RUNS = 5;

const TOTAL_SQL = 'SELECT COUNT(*) AS n FROM posts';
const BY_PLATFORM_SQL = 'SELECT platform, COUNT(*) AS n FROM posts GROUP BY platform';
const ACCOUNT_SQL = 'SELECT status, last_synced_at FROM accounts WHERE platform = :platform';
const RUNS_SQL = `
  SELECT started_at, endpoint, outcome, attempts, http_status, latency_ms, response_bytes,
         fetched_count, inserted_count, updated_count, skipped_count, error_code, error_message
  FROM sync_runs WHERE platform = :platform
  ORDER BY started_at DESC, id DESC
  LIMIT :limit`;

/** Post totals (overall and per platform) plus journal mode and foreign keys. */
function dbSummary(db) {
  const postsByPlatform = Object.fromEntries(PLATFORMS.map((p) => [p, 0]));
  for (const row of db.prepare(BY_PLATFORM_SQL).all()) postsByPlatform[row.platform] = row.n;
  const { journalMode, foreignKeys } = dbInfo(db);
  return {
    total_posts: db.prepare(TOTAL_SQL).get().n,
    posts_by_platform: postsByPlatform,
    journal_mode: journalMode,
    foreign_keys: foreignKeys,
  };
}

/** A sync_runs row → the API.md SyncRun shape. */
function toRun(row) {
  return {
    started_at: row.started_at,
    // Defence in depth: the refresh service stores no query string, and we
    // make sure none is ever shown even if one slipped in.
    endpoint: row.endpoint === null ? null : row.endpoint.split('?')[0],
    outcome: row.outcome,
    attempts: row.attempts,
    http_status: row.http_status,
    latency_ms: row.latency_ms,
    response_bytes: row.response_bytes,
    fetched: row.fetched_count,
    inserted: row.inserted_count,
    updated: row.updated_count,
    skipped: row.skipped_count,
    error: row.error_code === null ? null : { code: row.error_code, message: row.error_message ?? '' },
  };
}

/** Connection state and the last runs of one platform (connected or not). */
function platformSummary(db, platform) {
  const account = db.prepare(ACCOUNT_SQL).get({ platform });
  const runs = db.prepare(RUNS_SQL).all({ platform, limit: RECENT_RUNS });
  return {
    platform,
    connected: account !== undefined,
    status: account?.status ?? null,
    last_synced_at: account?.last_synced_at ?? null,
    recent_runs: runs.map(toRun),
  };
}

/** The whole Diagnostics response; `now` is the server clock at request time. */
export function getDiagnostics(db, now) {
  return {
    server_time: now.toISOString(),
    db: dbSummary(db),
    platforms: PLATFORMS.map((platform) => platformSummary(db, platform)),
  };
}
