// The CLI scripts only need the database, so they read DB_PATH directly
// instead of requiring the full backend configuration.
import dotenv from 'dotenv';

export function dbPathFromEnv() {
  dotenv.config({ quiet: true });
  return process.env.DB_PATH || './data/confluo.db';
}
