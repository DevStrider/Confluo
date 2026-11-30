// Device pairing: a team member runs `npm run pair` on the backend and types the
// one-time code into the app. Redeeming it creates a session. Only SHA-256
// hashes of codes and session tokens are ever stored.
import { ApiError } from '../errors.js';
import { transaction } from '../db/db.js';
import { newPairingCode, normalizePairingCode, randomToken, sha256 } from './tokens.js';

export const PAIRING_CODE_TTL_MS = 10 * 60_000;
export const SESSION_TTL_MS = 30 * 24 * 3600_000;

const iso = (ms) => new Date(ms).toISOString();

/** Creates a code valid for 10 minutes and returns its plaintext (shown once, never stored). */
export function createPairingCode(db, now) {
  const code = newPairingCode();
  db.prepare('INSERT INTO pairing_codes (code_hash, expires_at, created_at) VALUES (:hash, :expires, :now)').run({
    hash: sha256(normalizePairingCode(code)),
    expires: iso(now.getTime() + PAIRING_CODE_TTL_MS),
    now: now.toISOString(),
  });
  return code;
}

/** Single-use: marks the code used and creates a 30-day session in one transaction. */
export function redeemPairingCode(db, { code, deviceName, now }) {
  const nowIso = now.toISOString();
  return transaction(db, () => {
    const row = db.prepare('SELECT id FROM pairing_codes WHERE code_hash = :hash AND used_at IS NULL AND expires_at > :now')
      .get({ hash: sha256(normalizePairingCode(code)), now: nowIso });
    if (!row) throw new ApiError(400, 'invalid_code', 'That pairing code is invalid or expired.');
    db.prepare('UPDATE pairing_codes SET used_at = :now WHERE id = :id').run({ now: nowIso, id: row.id });

    const sessionToken = randomToken(32);
    const expiresAt = iso(now.getTime() + SESSION_TTL_MS);
    db.prepare(
    'INSERT INTO sessions (token_hash, device_name, created_at, last_used_at, expires_at)'
    + ' VALUES (:hash, :device, :now, :now, :expires)').run({
      hash: sha256(sessionToken), device: deviceName, now: nowIso, expires: expiresAt,
    });
    return { sessionToken, expiresAt };
  });
}

/**
 * In-memory limiter for POST /api/pair: at most `max` attempts per IP per window.
 * Stops brute-forcing the 8-character code through the public URL.
 */
export function pairRateLimiter({ clock, max = 5, windowMs = 15 * 60_000 }) {
  const attempts = new Map(); // ip -> timestamps (ms)
  return (req, res, next) => {
    const now = clock.now().getTime();
    const recent = (attempts.get(req.ip) ?? []).filter((t) => now - t < windowMs);
    if (recent.length >= max) {
      attempts.set(req.ip, recent);
      return next(new ApiError(429, 'too_many_attempts', 'Too many pairing attempts. Try again later.'));
    }
    recent.push(now);
    attempts.set(req.ip, recent);
    return next();
  };
}
