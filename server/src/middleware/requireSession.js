// Protects the /api routes: the app sends "Authorization: Bearer <session
// token>", and this turns it into req.userId.
import { getUserIdBySession } from '../db/accountsRepo.js';

export function requireSession(db) {
  return (req, res, next) => {
    const [, token] = /^Bearer (\S+)$/.exec(req.get('Authorization') ?? '') ?? [];
    const userId = getUserIdBySession(db, token);
    if (userId === null) return res.status(401).json({ error: 'Not signed in.' });
    req.userId = userId;
    next();
  };
}
