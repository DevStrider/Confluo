// One-time "state" values for OAuth. The server puts a random state in the
// login URL and only accepts a callback that brings the same state back,
// which stops forged callbacks (CSRF). Kept in memory: a restart just means
// the user taps "Log in" again.
import { randomBytes } from 'node:crypto';

export function createStateStore({ ttlMs = 600000, now = Date.now } = {}) {
  const pending = new Map(); // state -> { userId, platform, expiresAt }

  const sweep = () => {
    const t = now();
    for (const [state, entry] of pending) if (entry.expiresAt <= t) pending.delete(state);
  };

  return {
    /** @returns {string} a new random state for this login attempt */
    issue({ userId, platform }) {
      sweep();
      const state = randomBytes(24).toString('hex');
      pending.set(state, { userId, platform, expiresAt: now() + ttlMs });
      return state;
    },

    /** @returns {{ userId: number, platform: string } | null} null if unknown, used or expired */
    consume(state) {
      if (typeof state !== 'string') return null;
      const entry = pending.get(state);
      pending.delete(state);
      if (!entry || entry.expiresAt <= now()) return null;
      return { userId: entry.userId, platform: entry.platform };
    },
  };
}
