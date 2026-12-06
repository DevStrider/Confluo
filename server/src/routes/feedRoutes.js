// Refreshing the feed (platforms → database) and reading it (database → app).
import { Router } from 'express';

import { getAccounts } from '../db/accountsRepo.js';
import { queryFeed } from '../db/postsRepo.js';
import { requireSession } from '../middleware/requireSession.js';
import { refreshFeed } from '../services/refreshService.js';

const DEFAULT_LIMIT = 300;
const MAX_LIMIT = 500;

export function feedRoutes({ db, sources, providers, fetchFn }) {
  const router = Router();

  // Refreshes in progress, by user. A second request joins the running one:
  // renewing the same login token twice at once could invalidate it.
  const running = new Map();

  router.post('/api/feed/refresh', requireSession(db), async (req, res) => {
    const { userId } = req;
    if (getAccounts(db, userId).length === 0) {
      return res.status(400).json({ error: 'Connect at least one account first.' });
    }
    if (!running.has(userId)) {
      const refresh = refreshFeed({ db, userId, sources, providers, fetchFn }).finally(() => running.delete(userId));
      running.set(userId, refresh);
    }
    res.json(await running.get(userId));
  });

  router.get('/api/feed', requireSession(db), (req, res) => {
    const { before, limit: rawLimit = String(DEFAULT_LIMIT) } = req.query;
    const limit = /^\d+$/.test(rawLimit) ? Number(rawLimit) : NaN;
    if (!(limit >= 1 && limit <= MAX_LIMIT)) {
      return res.status(400).json({ error: `limit must be a whole number from 1 to ${MAX_LIMIT}.` });
    }
    if (before !== undefined && (typeof before !== 'string' || Number.isNaN(Date.parse(before)))) {
      return res.status(400).json({ error: 'before must be a date.' });
    }
    const posts = queryFeed(db, req.userId, { before, limit });
    res.json({ posts, nextBefore: posts.length === limit ? posts.at(-1).createdAt : null });
  });

  return router;
}
