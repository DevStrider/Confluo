// Users, sessions and linked platform accounts.
import { randomBytes } from 'node:crypto';

const toAccount = (row) => ({
  id: row.id,
  platform: row.platform,
  platformUserId: row.platform_user_id,
  username: row.username,
  accessToken: row.access_token,
  refreshToken: row.refresh_token,
  expiresAt: row.expires_at,
});

/** Creates a new anonymous user and returns its session token (64 hex chars). */
export function createSession(db) {
  const now = new Date().toISOString();
  const { lastInsertRowid } = db.prepare('INSERT INTO users (created_at) VALUES (?)').run(now);
  const token = randomBytes(32).toString('hex');
  db.prepare('INSERT INTO sessions (token, user_id, created_at) VALUES (?, ?, ?)').run(
    token,
    Number(lastInsertRowid),
    now,
  );
  return token;
}

/** @returns {number|null} the user id, or null for an unknown token */
export function getUserIdBySession(db, token) {
  if (typeof token !== 'string' || token === '') return null;
  const row = db.prepare('SELECT user_id FROM sessions WHERE token = ?').get(token);
  return row ? row.user_id : null;
}

/** Links (or re-links) a platform account; one per platform per user. */
export function saveAccount(db, userId, { platform, platformUserId, username, accessToken, refreshToken, expiresAt }) {
  db.prepare(
    `INSERT INTO accounts (user_id, platform, platform_user_id, username, access_token, refresh_token, expires_at)
     VALUES (?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT (user_id, platform) DO UPDATE SET
       platform_user_id = excluded.platform_user_id,
       username         = excluded.username,
       access_token     = excluded.access_token,
       refresh_token    = excluded.refresh_token,
       expires_at       = excluded.expires_at`,
  ).run(userId, platform, platformUserId, username, accessToken, refreshToken ?? null, expiresAt ?? null);
}

export function getAccounts(db, userId) {
  return db
    .prepare('SELECT * FROM accounts WHERE user_id = ? ORDER BY platform')
    .all(userId)
    .map(toAccount);
}

/**
 * Saves renewed tokens, but only if the row still holds the login they were
 * renewed from. It may have been disconnected meanwhile, and SQLite can reuse
 * its id for someone else's account.
 * @param {{ id: number, accessToken: string }} account as read before renewing
 */
export function updateTokens(db, account, { accessToken, refreshToken, expiresAt }) {
  db.prepare(
    'UPDATE accounts SET access_token = ?, refresh_token = ?, expires_at = ? WHERE id = ? AND access_token = ?',
  ).run(accessToken, refreshToken ?? null, expiresAt ?? null, account.id, account.accessToken);
}

/** Unlinks a platform and removes that platform's posts from the user's feed. */
export function deleteAccount(db, userId, platform) {
  db.prepare(
    'DELETE FROM user_posts WHERE user_id = ? AND post_id IN (SELECT id FROM posts WHERE platform = ?)',
  ).run(userId, platform);
  db.prepare('DELETE FROM accounts WHERE user_id = ? AND platform = ?').run(userId, platform);
}
