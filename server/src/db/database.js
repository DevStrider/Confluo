import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const schema = readFileSync(new URL('./schema.sql', import.meta.url), 'utf8');

/**
 * Opens (or creates) the SQLite database and makes sure every table exists.
 * @param {string} path a file path, or ':memory:' for tests
 * @returns {DatabaseSync}
 */
export function openDatabase(path) {
  const db = new DatabaseSync(path);
  db.exec('PRAGMA foreign_keys = ON');
  db.exec(schema);
  return db;
}

/** Runs fn inside BEGIN/COMMIT; any throw rolls everything back. */
export function inTransaction(db, fn) {
  db.exec('BEGIN');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}
