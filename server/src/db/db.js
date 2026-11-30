// Opens the SQLite database with Node's built-in node:sqlite driver and applies
// the schema. Every query in the app goes through db.prepare(sql) with bound
// parameters; nothing builds SQL from strings.
import { DatabaseSync } from 'node:sqlite';
import { readFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const SCHEMA_VERSION = 1;
const SCHEMA_SQL = readFileSync(join(dirname(fileURLToPath(import.meta.url)), 'schema.sql'), 'utf8');
const BUSY_TIMEOUT_MS = 5000;

/** Opens (creating if needed) the database, applies pragmas, migrates to the current schema. */
export function openDb(path) {
  if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
  const db = new DatabaseSync(path, { enableForeignKeyConstraints: true, timeout: BUSY_TIMEOUT_MS });
  // Set explicitly (even though the options above cover two of them) so the
  // configuration is visible in one place:
  db.exec('PRAGMA journal_mode = WAL');      // readers don't block the writer
  db.exec('PRAGMA foreign_keys = ON');       // ON DELETE CASCADE actually cascades
  db.exec(`PRAGMA busy_timeout = ${BUSY_TIMEOUT_MS}`); // wait instead of failing when locked
  db.exec('PRAGMA synchronous = NORMAL');    // safe with WAL, faster commits
  migrate(db);
  return db;
}

function migrate(db) {
  const { user_version: version } = db.prepare('PRAGMA user_version').get();
  if (version >= SCHEMA_VERSION) return;
  transaction(db, () => {
    db.exec(SCHEMA_SQL);
    db.exec(`PRAGMA user_version = ${SCHEMA_VERSION}`);
  });
}

/**
 * Runs fn inside BEGIN IMMEDIATE … COMMIT. IMMEDIATE takes the write lock up
 * front, so the reads inside fn see a state no other writer can change before
 * COMMIT. Any throw rolls everything back and is rethrown. Not re-entrant.
 */
export function transaction(db, fn) {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    if (db.isTransaction) db.exec('ROLLBACK');
    throw err;
  }
}

/** Read back the settings that matter, for startup logs and diagnostics. */
export function dbInfo(db) {
  return {
    journalMode: db.prepare('PRAGMA journal_mode').get().journal_mode,
    foreignKeys: db.prepare('PRAGMA foreign_keys').get().foreign_keys === 1,
  };
}

/** Deletes one-time secrets that are expired or used, and diagnostics older than 7 days. */
export function cleanupExpired(db, now = new Date()) {
  // node:sqlite rejects unknown named parameters, so each statement gets exactly its own.
  const at = { now: now.toISOString() };
  const weekAgo = { weekAgo: new Date(now.getTime() - 7 * 24 * 3600_000).toISOString() };
  transaction(db, () => {
    db.prepare('DELETE FROM pairing_codes WHERE expires_at < :now OR used_at IS NOT NULL').run(at);
    db.prepare('DELETE FROM oauth_states WHERE expires_at < :now OR used_at IS NOT NULL').run(at);
    db.prepare('DELETE FROM pending_connections WHERE expires_at < :now OR used_at IS NOT NULL').run(at);
    db.prepare('DELETE FROM sync_runs WHERE started_at < :weekAgo').run(weekAgo);
  });
}
