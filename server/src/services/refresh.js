// POST /api/refresh: fetch the latest posts from every connected platform and
// store them without duplicates (spec §7, §8.5–8.7).
//
//  • Single-flight: concurrent calls share the run in progress.
//  • Cooldown: within 30 s of the last run → 429 refresh_cooldown.
//  • Fetch concurrently, commit sequentially, one transaction per platform,
//    so one platform failing never discards the other's posts.
//  • Before committing, re-check (inside the transaction) that the account is
//    still the same one; if it was disconnected or replaced, discard the posts.
//  • Every platform's outcome is recorded in sync_runs for diagnostics.
import { ApiError } from '../errors.js';
import { transaction } from '../db/db.js';
import { UpstreamError } from '../platforms/errors.js';
import { shouldRefresh } from '../auth/instagram-oauth.js';

export const COOLDOWN_MS = 30_000;
export const REFRESH_BUDGET_MS = 45_000;

const NAMES = { instagram: 'Instagram', mastodon: 'Mastodon' };
const MESSAGES = {
  timeout: (p) => `${p} did not respond in time.`,
  network: (p) => `Could not reach ${p}.`,
  auth_expired: (p) => `${p} login expired. Reconnect the account.`,
  rate_limited: (p) => `${p} rate limit reached. Try again later.`,
  partial: (p) => `${p} is still preparing your feed; some posts may be missing.`,
  upstream_error: (p) => `${p} is having problems. Try again later.`,
  invalid_payload: (p) => `${p} sent a response Confluo could not read.`,
  account_changed: (p) => `The ${p} account changed during the refresh.`,
};
const errorJson = (platform, code) => ({ code, message: (MESSAGES[code] ?? MESSAGES.invalid_payload)(NAMES[platform]) });

class AccountChanged extends Error {}

/** Rejects with a timeout UpstreamError if the promise hasn't settled by the deadline. */
function withDeadline(promise, deadline) {
  let timer;
  const expiry = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new UpstreamError('timeout', 'Refresh time budget exhausted')), Math.max(0, deadline - Date.now()));
  });
  return Promise.race([promise, expiry]).finally(() => clearTimeout(timer));
}

/**
 * Inserts new posts and updates known ones. MUST run inside transaction().
 * UNIQUE(account_id, platform_post_id) makes duplicates impossible; the
 * existence check beforehand is only used to count inserted vs updated.
 */
export function upsertPosts(db, { accountId, platform, posts, now }) {
  const exists = db.prepare('SELECT id FROM posts WHERE account_id = :accountId AND platform_post_id = :postId');
  const upsert = db.prepare(
    'INSERT INTO posts (account_id, platform, platform_post_id, author_id, author_handle, author_name, author_avatar_url,'
    + ' content_text, content_warning, is_sensitive, boosted_by, permalink, created_at, edited_at, first_fetched_at, last_fetched_at)'
    + ' VALUES (:accountId, :platform, :postId, :authorId, :authorHandle, :authorName, :authorAvatarUrl,'
    + ' :text, :contentWarning, :sensitive, :boostedBy, :permalink, :createdAt, :editedAt, :now, :now)'
    + ' ON CONFLICT (account_id, platform_post_id) DO UPDATE SET'
    + ' author_handle = excluded.author_handle, author_name = excluded.author_name, author_avatar_url = excluded.author_avatar_url,'
    + ' content_text = excluded.content_text, content_warning = excluded.content_warning, is_sensitive = excluded.is_sensitive,'
    + ' boosted_by = COALESCE(excluded.boosted_by, posts.boosted_by), permalink = excluded.permalink, edited_at = excluded.edited_at,'
    + ' last_fetched_at = excluded.last_fetched_at'
    + ' RETURNING id',
  );
  const clearMedia = db.prepare('DELETE FROM media WHERE post_id = :postId');
  const addMedia = db.prepare(
    'INSERT INTO media (post_id, position, type, url, preview_url, alt_text) VALUES (:postId, :position, :type, :url, :previewUrl, :altText)',
  );

  let inserted = 0;
  let updated = 0;
  const seen = new Set();
  for (const post of posts) {
    const known = seen.has(post.platformPostId) || exists.get({ accountId, postId: post.platformPostId });
    const { id } = upsert.get({
      accountId, platform, postId: post.platformPostId, authorId: post.authorId, authorHandle: post.authorHandle,
      authorName: post.authorName, authorAvatarUrl: post.authorAvatarUrl, text: post.text, contentWarning: post.contentWarning,
      sensitive: post.sensitive ? 1 : 0, boostedBy: post.boostedBy, permalink: post.permalink, createdAt: post.createdAt,
      editedAt: post.editedAt, now: now.toISOString(),
    });
    if (!seen.has(post.platformPostId)) { if (known) updated += 1; else inserted += 1; }
    seen.add(post.platformPostId);
    // Media URLs are rewritten every time: Instagram's CDN links expire.
    clearMedia.run({ postId: id });
    post.media.forEach((m, position) => addMedia.run({
      postId: id, position, type: m.type, url: m.url, previewUrl: m.previewUrl, altText: m.altText,
    }));
  }
  return { inserted, updated };
}

export function createRefresher({ db, platforms, oauth = {}, clock, logger, cooldownMs = COOLDOWN_MS, budgetMs = REFRESH_BUDGET_MS }) {
  let inFlight = null;
  let lastFinishedAt = null;

  /** Fetch one platform. Never throws: returns { ok, fetch | error, newToken }. */
  async function fetchPlatform(account, deadline) {
    try {
      let accessToken = account.access_token;
      let newToken = null;
      if (account.platform === 'instagram' && account.token_expires_at && oauth.instagram?.refreshLongLived
          && shouldRefresh({ issuedAt: new Date(account.token_issued_at), expiresAt: new Date(account.token_expires_at), now: clock.now() })) {
        try {
          newToken = await oauth.instagram.refreshLongLived({ accessToken, now: clock.now(), deadline });
          accessToken = newToken.accessToken;
        } catch (err) {
          if (err.code === 'auth_expired') throw err;
          logger?.warn('instagram token refresh failed; using current token', { reason: err.code });
        }
      }
      const args = account.platform === 'instagram'
        ? { accessToken, deadline, profile: { platformUserId: account.platform_user_id, handle: account.handle, displayName: account.display_name, avatarUrl: account.avatar_url } }
        : { accessToken, deadline, instance: account.instance };
      const fetch = await withDeadline(platforms[account.platform].fetchLatest(args), deadline);
      return { ok: true, fetch, newToken };
    } catch (err) {
      return { ok: false, error: err instanceof UpstreamError ? err : new UpstreamError('invalid_payload', 'Unexpected fetch failure') };
    }
  }

  /** Commit one platform's posts after checking the account is unchanged. Returns the platform result. */
  function commitPlatform(account, outcome, now) {
    const base = { platform: account.platform, fetched: 0, inserted: 0, updated: 0, skipped: 0 };
    if (!outcome.ok) {
      const err = outcome.error;
      if (err.code === 'auth_expired') {
        db.prepare("UPDATE accounts SET status = 'reauth_required', updated_at = :now WHERE id = :id AND platform_user_id = :userId")
          .run({ now: now.toISOString(), id: account.id, userId: account.platform_user_id });
      }
      return {
        ...base, outcome: 'error', attempts: err.attempts ?? null, http_status: err.status ?? null,
        latency_ms: err.latencyMs ?? null, response_bytes: err.status ? err.bytes ?? null : null,
        endpoint: err.endpoint ?? null, error: errorJson(account.platform, err.code),
      };
    }

    const { fetch, newToken } = outcome;
    const measured = {
      attempts: fetch.metrics.attempts ?? null, http_status: fetch.metrics.status ?? null,
      latency_ms: fetch.metrics.latencyMs ?? null, response_bytes: fetch.metrics.bytes ?? null, endpoint: fetch.metrics.endpoint ?? null,
    };
    try {
      const counts = transaction(db, () => {
        const still = db.prepare('SELECT 1 AS ok FROM accounts WHERE id = :id AND platform_user_id = :userId')
          .get({ id: account.id, userId: account.platform_user_id });
        if (!still) throw new AccountChanged();
        const result = upsertPosts(db, { accountId: account.id, platform: account.platform, posts: fetch.posts, now });
        db.prepare("UPDATE accounts SET last_synced_at = :now, status = 'ok', updated_at = :now WHERE id = :id")
          .run({ now: now.toISOString(), id: account.id });
        if (newToken) {
          db.prepare('UPDATE accounts SET access_token = :token, token_issued_at = :now, token_expires_at = :expires WHERE id = :id')
            .run({ token: newToken.accessToken, now: now.toISOString(), expires: newToken.expiresAt.toISOString(), id: account.id });
        }
        return result;
      });
      return {
        ...base, outcome: fetch.partial ? 'partial' : 'success', fetched: fetch.posts.length, skipped: fetch.skipped ?? 0,
        inserted: counts.inserted, updated: counts.updated, ...measured,
        error: fetch.partial ? errorJson(account.platform, 'partial') : null,
      };
    } catch (err) {
      if (err instanceof AccountChanged) {
        return { ...base, outcome: 'skipped', fetched: fetch.posts.length, ...measured, error: errorJson(account.platform, 'account_changed') };
      }
      // e.g. a CHECK constraint rejected a value: the whole platform batch was rolled back.
      logger?.error('refresh commit failed', { platform: account.platform, error: err });
      return { ...base, outcome: 'error', fetched: fetch.posts.length, ...measured, error: errorJson(account.platform, 'invalid_payload') };
    }
  }

  function recordRun(result, startedAt, finishedAt) {
    db.prepare(
      'INSERT INTO sync_runs (platform, started_at, finished_at, outcome, endpoint, attempts, http_status, latency_ms, response_bytes,'
      + ' fetched_count, inserted_count, updated_count, skipped_count, error_code, error_message)'
      + ' VALUES (:platform, :startedAt, :finishedAt, :outcome, :endpoint, :attempts, :httpStatus, :latency, :bytes,'
      + ' :fetched, :inserted, :updated, :skipped, :errorCode, :errorMessage)',
    ).run({
      platform: result.platform, startedAt, finishedAt, outcome: result.outcome, endpoint: result.endpoint, attempts: result.attempts,
      httpStatus: result.http_status, latency: result.latency_ms, bytes: result.response_bytes, fetched: result.fetched,
      inserted: result.inserted, updated: result.updated, skipped: result.skipped,
      errorCode: result.error?.code ?? null, errorMessage: result.error?.message ?? null,
    });
  }

  async function run() {
    const startedAt = clock.now().toISOString();
    const deadline = new Date(Date.now() + budgetMs);
    const accounts = db.prepare('SELECT * FROM accounts ORDER BY platform').all();
    const outcomes = await Promise.all(accounts.map((a) => fetchPlatform(a, deadline)));
    const finishedAt = clock.now().toISOString();
    const results = accounts.map((account, i) => {
      const result = commitPlatform(account, outcomes[i], clock.now());
      recordRun(result, startedAt, finishedAt);
      const { endpoint, ...publicResult } = result; // endpoint is for diagnostics, not the refresh response
      return publicResult;
    });
    logger?.info('refresh finished', { platforms: results.map((r) => `${r.platform}:${r.outcome}`).join(',') });
    return { started_at: startedAt, finished_at: clock.now().toISOString(), platforms: results };
  }

  return {
    refresh() {
      if (inFlight) return inFlight;
      if (lastFinishedAt !== null) {
        const waitMs = cooldownMs - (clock.now().getTime() - lastFinishedAt);
        if (waitMs > 0) {
          return Promise.reject(new ApiError(429, 'refresh_cooldown', 'Already up to date.', { retry_after_s: Math.ceil(waitMs / 1000) }));
        }
      }
      inFlight = run().finally(() => {
        lastFinishedAt = clock.now().getTime();
        inFlight = null;
      });
      return inFlight;
    },
  };
}

/** Mounts POST /refresh on the (session-protected) /api router. */
export function mountRefreshRoutes(router, deps) {
  if (!deps.platforms) return;
  const refresher = createRefresher(deps);
  router.post('/refresh', async (req, res) => {
    res.json(await refresher.refresh());
  });
}

