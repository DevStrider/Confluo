// Sessions and linked accounts.
import { Router } from 'express';

import { createSession, deleteAccount, getAccounts } from '../db/accountsRepo.js';
import { requireSession } from '../middleware/requireSession.js';
import { isPlatform } from '../platforms/platforms.js';

export function sessionRoutes({ db }) {
  const router = Router();

  // First start of the app: an anonymous session, before any login.
  router.post('/api/session', (req, res) => {
    res.status(201).json({ token: createSession(db) });
  });

  // Which accounts are linked. The OAuth tokens never leave the server.
  router.get('/api/me', requireSession(db), (req, res) => {
    res.json({ accounts: getAccounts(db, req.userId).map(({ platform, username }) => ({ platform, username })) });
  });

  router.delete('/api/accounts/:platform', requireSession(db), (req, res) => {
    const { platform } = req.params;
    if (!isPlatform(platform)) return res.status(404).json({ error: 'Unknown platform.' });
    deleteAccount(db, req.userId, platform);
    res.status(204).end();
  });

  return router;
}
