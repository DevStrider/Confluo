// Mastodon: fetches the home timeline and normalises each Status into the shared
// NormalizedPost shape (see instagram.js for the full field list).
// A boost is stored as the ORIGINAL status (its id, author and text) with
// boostedBy set to the booster, so the same post boosted twice is one row.
import { safeUrl } from './safe-url.js';
import { httpRequest } from './http.js';
import { UpstreamError } from './errors.js';
import { htmlToText } from './html.js';

const TIMELINE_LIMIT = 40; // the documented maximum for /timelines/home
const MEDIA_TYPES = { image: 'image', video: 'video', gifv: 'gif' }; // audio/unknown are not shown

/** Any parseable date string → 'YYYY-MM-DDTHH:MM:SS.sssZ', or null. */
function toIso(value) {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

/**
 * '@user@host' for every account. Remote accounts already carry their domain in `acct`;
 * local accounts get the host of the instance we contacted.
 */
function handleOf(account, instanceHost) {
  const acct = account?.acct || account?.username;
  if (!acct) return null;
  if (acct.includes('@') || !instanceHost) return `@${acct}`;
  return `@${acct}@${instanceHost}`;
}

/** MediaAttachment → media entry; null for types the app cannot show. `url` may be null while processing. */
function toMedia(attachment) {
  const type = MEDIA_TYPES[attachment?.type];
  if (!type) return null;
  return { type, url: safeUrl(attachment.url), previewUrl: safeUrl(attachment.preview_url), altText: attachment.description ?? null };
}

/**
 * @param {object} status a Mastodon Status entity from the home timeline
 * @param {{ instanceHost?: string }} [options] host of the instance the timeline came from
 *        (e.g. 'mastodon.social'); it completes handles of local accounts. Without it,
 *        local handles are just '@user'.
 * @returns {object|null} NormalizedPost, or null if id, created_at or the author is missing
 */
export function normalizeMastodonStatus(status, { instanceHost } = {}) {
  const original = status?.reblog ?? status;
  const createdAt = toIso(original?.created_at);
  const authorHandle = handleOf(original?.account, instanceHost);
  if (!original?.id || !createdAt || !original.account?.id || !authorHandle) return null;
  const { account } = original;
  return {
    platformPostId: String(original.id),
    authorId: String(account.id),
    authorHandle,
    authorName: account.display_name || null,
    authorAvatarUrl: safeUrl(account.avatar_static) ?? safeUrl(account.avatar),
    text: htmlToText(original.content) || null,
    contentWarning: original.spoiler_text || null,
    sensitive: original.sensitive === true,
    boostedBy: status.reblog ? handleOf(status.account, instanceHost) : null,
    permalink: safeUrl(original.url) ?? safeUrl(original.uri),
    createdAt,
    editedAt: toIso(original.edited_at),
    media: (original.media_attachments ?? []).map(toMedia).filter(Boolean),
  };
}

/** X-RateLimit-Reset is an ISO 8601 timestamp per the Mastodon docs; undefined if absent or unparseable. */
function resetTimeOf(headers) {
  const iso = toIso(headers.get('x-ratelimit-reset'));
  return iso ? new Date(iso) : undefined;
}

/** What an HTTP result contributes to metrics and errors (never the request headers, which hold the token). */
function measurements({ status, latencyMs, bytes, attempts, endpoint }) {
  return { endpoint, status, latencyMs, bytes, attempts };
}

/** Maps a non-2xx timeline response to an UpstreamError (never including the token). */
function errorFor(result) {
  const { status } = result;
  const details = measurements(result);
  if (status === 401) return new UpstreamError('auth_expired', 'Mastodon rejected the access token (HTTP 401)', details);
  if (status === 429) {
    const resetAt = resetTimeOf(result.headers);
    return new UpstreamError('rate_limited', 'Mastodon rate limit reached (HTTP 429)', resetAt ? { ...details, resetAt } : details);
  }
  return new UpstreamError('invalid_payload', `Mastodon returned HTTP ${status}`, details);
}

/**
 * Fetches and normalises one page (40) of the home timeline.
 * @param {{ instance: string, accessToken: string, deadline?: Date, retryDelayMs?: number }} args
 * @returns {Promise<{ posts, skipped, partial, metrics: { endpoint, status, latencyMs, bytes, attempts } }>}
 *          partial is true on HTTP 206 (the home feed is being regenerated).
 */
export async function fetchLatest({ instance, accessToken, deadline, retryDelayMs }) {
  const base = String(instance).replace(/\/+$/, '');
  const result = await httpRequest({
    url: `${base}/api/v1/timelines/home?limit=${TIMELINE_LIMIT}`,
    headers: { authorization: `Bearer ${accessToken}` },
    retries: 1, retryDelayMs, deadline, // idempotent read: one retry allowed
  });
  if (result.status < 200 || result.status > 299) throw errorFor(result);
  if (!Array.isArray(result.body)) throw new UpstreamError('invalid_payload', 'Mastodon timeline was not an array', measurements(result));

  // Handles use the host we contacted, never a domain taken from the response.
  const instanceHost = new URL(base).hostname;
  const normalised = result.body.map((status) => normalizeMastodonStatus(status, { instanceHost }));
  const posts = normalised.filter(Boolean);
  return {
    posts,
    skipped: normalised.length - posts.length,
    partial: result.status === 206,
    metrics: measurements(result),
  };
}
