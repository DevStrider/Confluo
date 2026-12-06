// "Refresh the feed": for every linked account, get a valid token, fetch the
// latest posts and save them. Accounts are independent, so Tumblr being down
// never stops Twitch from updating.
import { ensureFreshToken } from '../auth/tokenService.js';
import { getAccounts } from '../db/accountsRepo.js';
import { upsertPosts } from '../db/postsRepo.js';
import { ApiError } from '../http/fetchJson.js';
import { LABELS } from '../platforms/platforms.js';

async function fetchPosts({ db, account, source, provider, fetchFn }) {
  const token = await ensureFreshToken({ db, account, provider, fetchFn });
  try {
    return await source.fetchLatestPosts(token, account);
  } catch (err) {
    // Rejected although it looked valid: renew it and try once more. If
    // ensureFreshToken just renewed it, or can't, there is nothing left to try.
    const canRetry = err instanceof ApiError && err.status === 401 && account.refreshToken && token === account.accessToken;
    if (!canRetry) throw err;
    const renewed = await ensureFreshToken({ db, account, provider, fetchFn, force: true });
    return source.fetchLatestPosts(renewed, account);
  }
}

/** What the app shows for a failed platform; `code` picks the banner. */
function describeError(platform, err) {
  const label = LABELS[platform];
  if (err instanceof ApiError && (err.status === 401 || err.status === 403)) {
    return { platform, code: 'reconnect', message: `${label} login expired. Please reconnect.` };
  }
  if (err instanceof ApiError && err.status === 0) {
    return { platform, code: 'network', message: `Could not reach ${label}. Check your connection.` };
  }
  return { platform, code: 'failed', message: `${label} could not be refreshed: ${err.message}` };
}

/**
 * @param {{ db, userId: number, sources: object, providers: object, fetchFn: typeof fetch }} options
 *   sources and providers are keyed by platform: { twitch, tumblr }
 * @returns {Promise<{ inserted: number, updated: number, added: number,
 *   errors: Array<{ platform: string, code: 'reconnect'|'network'|'failed', message: string }> }>}
 *   inserted/updated = database rows; added = posts new to this user's feed
 */
export async function refreshFeed({ db, userId, sources, providers, fetchFn }) {
  const accounts = getAccounts(db, userId);
  const results = await Promise.allSettled(
    accounts.map(async (account) => {
      const { platform } = account;
      const posts = await fetchPosts({ db, account, source: sources[platform], provider: providers[platform], fetchFn });
      // Disconnected (or switched to another account) while we were fetching?
      const stillLinked = getAccounts(db, userId).some(
        (a) => a.platform === platform && a.platformUserId === account.platformUserId,
      );
      return upsertPosts(db, userId, stillLinked ? posts : []);
    }),
  );

  const summary = { inserted: 0, updated: 0, added: 0, errors: [] };
  results.forEach((result, i) => {
    if (result.status === 'fulfilled') {
      summary.inserted += result.value.inserted;
      summary.updated += result.value.updated;
      summary.added += result.value.added;
    } else {
      summary.errors.push(describeError(accounts[i].platform, result.reason));
    }
  });
  return summary;
}
