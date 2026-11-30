// npm run sessions -- list | revoke <id> | revoke-all
// Shows paired devices and revokes them. Never prints token hashes.
import { openDb } from '../src/db/db.js';
import { listSessions, revokeSession, revokeAllSessions } from '../src/security/sessions.js';
import { dbPathFromEnv } from './db-path.js';

const [command = 'list', id] = process.argv.slice(2);
const db = openDb(dbPathFromEnv());
const now = new Date();
if (command === 'list') {
  const rows = listSessions(db).map((s) => ({
    ...s, state: s.revoked_at ? 'revoked' : s.expires_at <= now.toISOString() ? 'expired' : 'active',
  }));
  console.table(rows);
} else if (command === 'revoke' && /^\d+$/.test(id ?? '')) {
  console.log(revokeSession(db, Number(id), now) ? `Session ${id} revoked.` : `No active session ${id}.`);
} else if (command === 'revoke-all') {
  console.log(`Revoked ${revokeAllSessions(db, now)} session(s).`);
} else {
  console.error('Usage: npm run sessions -- list | revoke <id> | revoke-all');
  process.exitCode = 2;
}
db.close();
