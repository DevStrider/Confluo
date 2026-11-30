// Session checks for every /api route (except pairing). The app sends
// "Authorization: Bearer <token>"; we look up SHA-256(token) and reject
// unknown, expired (30 days) and revoked sessions with 401.
import { ApiError } from '../errors.js';
import { sha256 } from './tokens.js';

const TOUCH_INTERVAL_MS = 60_000;
const unauthenticated = () => new ApiError(401, 'unauthenticated', 'Please pair this device again.');

export function requireSession(db, clock) {
  const find = db.prepare(
    'SELECT id, device_name, last_used_at FROM sessions'
    + ' WHERE token_hash = :hash AND revoked_at IS NULL AND expires_at > :now');
  const touch = db.prepare('UPDATE sessions SET last_used_at = :now WHERE id = :id');
  return (req, res, next) => {
    const match = /^Bearer ([A-Za-z0-9_-]{20,200})$/.exec(req.get('authorization') ?? '');
    if (!match) return next(unauthenticated());
    const now = clock.now();
    const session = find.get({ hash: sha256(match[1]), now: now.toISOString() });
    if (!session) return next(unauthenticated());
    // Write at most once a minute: keeps "last seen" useful without a write per request.
    if (now.getTime() - Date.parse(session.last_used_at) >= TOUCH_INTERVAL_MS) {
      touch.run({ now: now.toISOString(), id: session.id });
    }
    req.session = { id: session.id, deviceName: session.device_name };
    return next();
  };
}

export function revokeSession(db, id, now) {
  return db.prepare('UPDATE sessions SET revoked_at = :now WHERE id = :id AND revoked_at IS NULL')
    .run({ now: now.toISOString(), id }).changes;
}

export function revokeAllSessions(db, now) {
  return db.prepare('UPDATE sessions SET revoked_at = :now WHERE revoked_at IS NULL').run({ now: now.toISOString() }).changes;
}

/** For the CLI: everything except the token hash. */
export function listSessions(db) {
  return db.prepare('SELECT id, device_name, created_at, last_used_at, expires_at, revoked_at FROM sessions ORDER BY id').all();
}
