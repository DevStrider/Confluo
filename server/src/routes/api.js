// The /api router: pairing is public, everything after requireSession needs a
// valid bearer session. Feature routes are added here as they are built.
import express from 'express';
import { ApiError } from '../errors.js';
import { pairRateLimiter, redeemPairingCode } from '../security/pairing.js';
import { requireSession, revokeSession } from '../security/sessions.js';

function deviceNameFrom(body) {
  const name = typeof body?.device_name === 'string' ? body.device_name.trim() : '';
  return name ? name.slice(0, 100) : 'Unnamed device';
}

export function apiRouter(deps) {
  const { db, clock, logger } = deps;
  const router = express.Router();

  router.post('/pair', pairRateLimiter({ clock }), (req, res) => {
    if (typeof req.body?.code !== 'string') throw new ApiError(400, 'invalid_code', 'That pairing code is invalid or expired.');
    try {
      const { sessionToken, expiresAt } = redeemPairingCode(db, { code: req.body.code, deviceName: deviceNameFrom(req.body), now: clock.now() });
      logger.info('device paired', { device: deviceNameFrom(req.body) });
      res.status(201).json({ session_token: sessionToken, expires_at: expiresAt });
    } catch (err) {
      if (err instanceof ApiError) logger.warn('pairing failed', { ip: req.ip });
      throw err;
    }
  });

  router.use(requireSession(db, clock));

  router.post('/session/logout', (req, res) => {
    revokeSession(db, req.session.id, clock.now());
    res.status(204).end();
  });

  for (const mount of deps.extraRoutes ?? []) mount(router, deps);
  return router;
}
