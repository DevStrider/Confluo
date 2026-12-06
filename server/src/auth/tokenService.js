// Keeps a linked account's access token usable without asking the user to log in again.
import { updateTokens } from '../db/accountsRepo.js';
import { ApiError } from '../http/fetchJson.js';
import { refreshAccessToken } from './oauth.js';

const EXPIRY_MARGIN_MS = 60_000; // renew a minute early, so it can't expire mid-request
const REFRESH_REJECTED = [400, 401, 403]; // the platform no longer accepts our refresh token

/**
 * Returns a usable access token, renewing (and saving) it when it is about to expire.
 * @param {{ db, account, provider, fetchFn, now?: number, force?: boolean }} options
 *   force = renew even if the token still looks valid
 * @throws {ApiError} 401 when the user has to log in again; other statuses (0 = offline) unchanged
 */
export async function ensureFreshToken({ db, account, provider, fetchFn, now = Date.now(), force = false }) {
  const expiring = account.expiresAt != null && account.expiresAt - EXPIRY_MARGIN_MS <= now;
  if (!account.refreshToken || !(expiring || force)) return account.accessToken;

  let tokens;
  try {
    tokens = await refreshAccessToken(provider, { refreshToken: account.refreshToken, fetchFn, now });
  } catch (err) {
    if (err instanceof ApiError && REFRESH_REJECTED.includes(err.status)) {
      throw new ApiError(account.platform, 401, err.message);
    }
    throw err;
  }
  updateTokens(db, account.id, tokens);
  return tokens.accessToken;
}
