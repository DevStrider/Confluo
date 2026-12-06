// Logging in with Twitch or Tumblr (OAuth2). The app opens /start in a
// browser sheet; the platform sends the browser back to /callback; and we
// send it on to confluo://auth?..., which closes the sheet.
import { Router } from 'express';

import { buildAuthorizeUrl, exchangeCode } from '../auth/oauth.js';
import { deleteAccount, getAccounts, getUserIdBySession, saveAccount } from '../db/accountsRepo.js';
import { ApiError } from '../http/fetchJson.js';
import { isPlatform, LABELS } from '../platforms/platforms.js';

/** A login problem with a message meant for the user. */
class LoginError extends Error {}

export function authRoutes({ db, config, providers, sources, stateStore, fetchFn }) {
  const router = Router();
  // Must be identical in both steps, and registered in the platform's developer console.
  const redirectUri = (platform) => `${config.publicBaseUrl}/auth/${platform}/callback`;

  router.param('platform', (req, res, next, platform) => {
    if (!isPlatform(platform)) return res.status(404).json({ error: 'Unknown platform.' });
    next();
  });

  router.get('/auth/:platform/start', (req, res) => {
    const { platform } = req.params;
    const userId = getUserIdBySession(db, req.query.session);
    if (userId === null) return res.status(401).json({ error: 'Not signed in.' });
    const state = stateStore.issue({ userId, platform });
    res.redirect(buildAuthorizeUrl(providers[platform], { redirectUri: redirectUri(platform), state }));
  });

  async function finishLogin(platform, { code, state, error, error_description: description }) {
    const login = stateStore.consume(state);
    if (!login || login.platform !== platform) throw new LoginError('This login link expired. Please try again.');
    if (error === 'access_denied') throw new LoginError('Login was cancelled.');
    if (error || typeof code !== 'string') {
      throw new LoginError(`${LABELS[platform]} login failed: ${description ?? error ?? 'no login code received'}`);
    }

    const tokens = await exchangeCode(providers[platform], { code, redirectUri: redirectUri(platform), fetchFn });
    const profile = await sources[platform].getProfile(tokens.accessToken);

    // A different account than before: its feed must not mix with the old one's.
    const previous = getAccounts(db, login.userId).find((a) => a.platform === platform);
    if (previous && previous.platformUserId !== profile.platformUserId) deleteAccount(db, login.userId, platform);
    saveAccount(db, login.userId, { platform, ...profile, ...tokens });
  }

  // Always ends in the app, also on errors; otherwise the login sheet would hang.
  router.get('/auth/:platform/callback', async (req, res) => {
    const { platform } = req.params;
    const result = new URLSearchParams({ platform, status: 'ok' });
    try {
      await finishLogin(platform, req.query);
    } catch (err) {
      let message = err.message;
      if (!(err instanceof LoginError)) {
        console.error(`${platform} login failed:`, err);
        message = `${LABELS[platform]} login failed: ${err instanceof ApiError ? err.message : 'please try again'}`;
      }
      result.set('status', 'error');
      result.set('message', message);
    }
    res.redirect(`${config.appScheme}://auth?${result}`);
  });

  return router;
}
