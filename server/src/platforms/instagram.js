// Instagram (API with Instagram Login): fetches the logged-in account's latest
// media and normalises each item into the shared NormalizedPost shape.
//
// NormalizedPost = { platformPostId, authorId, authorHandle, authorName, authorAvatarUrl,
//   text, contentWarning, sensitive, boostedBy, permalink, createdAt, editedAt,
//   media: [{ type: 'image'|'video'|'gif', url, previewUrl, altText }] }
// Nullable fields are always null (never undefined); dates are canonical ISO UTC.
import { safeUrl } from './safe-url.js';
import { httpRequest } from './http.js';
import { UpstreamError } from './errors.js';
import { classifyInstagramError } from './instagram-errors.js';
import { IG_GRAPH } from '../auth/instagram-oauth.js';

const MEDIA_FIELDS = 'id,caption,media_type,media_url,thumbnail_url,permalink,timestamp,username,children{media_type,media_url,thumbnail_url}';
const CHILD_FIELDS = 'media_type,media_url,thumbnail_url';
const PAGE_LIMIT = '25';

/** Any parseable date string → 'YYYY-MM-DDTHH:MM:SS.sssZ', or null. Instagram sends '+0000' offsets. */
function toIso(value) {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

/** One Instagram media object (top-level IMAGE/VIDEO or a carousel child) → a media entry, or null. */
function toMedia({ media_type: type, media_url: url, thumbnail_url: thumb }) {
  if (type === 'IMAGE') return { type: 'image', url: safeUrl(url), previewUrl: null, altText: null };
  // media_url is omitted for videos with licensed audio: keep the video with url null and its thumbnail.
  if (type === 'VIDEO') return { type: 'video', url: safeUrl(url), previewUrl: safeUrl(thumb), altText: null };
  return null;
}

/** IMAGE/VIDEO → one entry; CAROUSEL_ALBUM → one entry per child, in order. */
function mediaOf(item) {
  const sources = item.media_type === 'CAROUSEL_ALBUM' ? (item.children?.data ?? []) : [item];
  return sources.map(toMedia).filter(Boolean);
}

/**
 * @param {object} item one element of /me/media `data`
 * @param {{ platformUserId, handle, displayName?, avatarUrl? }} profile the connected account (the author of all its media)
 * @returns {object|null} NormalizedPost, or null if id/timestamp is missing (the caller counts it as skipped)
 */
export function normalizeInstagramMedia(item, profile) {
  const createdAt = toIso(item?.timestamp);
  if (!item?.id || !createdAt) return null;
  return {
    platformPostId: String(item.id),
    authorId: String(profile.platformUserId),
    authorHandle: profile.handle,
    authorName: profile.displayName ?? null,
    authorAvatarUrl: safeUrl(profile.avatarUrl),
    text: item.caption || null,
    contentWarning: null, // Instagram has no content warnings or boosts
    sensitive: false,
    boostedBy: null,
    permalink: safeUrl(item.permalink),
    createdAt,
    editedAt: null,
    media: mediaOf(item),
  };
}

/** The measurements an UpstreamError carries for diagnostics (never the URL, which holds the token). */
function measurements({ status, latencyMs, bytes, attempts, endpoint }) {
  return { status, latencyMs, bytes, attempts, endpoint };
}

/** GET with the token as a query parameter (as Instagram documents); one retry because it is an idempotent read. */
async function graphGet(path, params, { accessToken, deadline, retryDelayMs, baseUrl }) {
  const url = new URL(`${baseUrl}${path}`);
  url.search = new URLSearchParams({ ...params, access_token: accessToken }).toString();
  const result = await httpRequest({ url: url.toString(), retries: 1, retryDelayMs, deadline });
  const code = classifyInstagramError(result);
  if (code) {
    throw new UpstreamError(code, `Instagram returned HTTP ${result.status}`, measurements(result));
  }
  if (!Array.isArray(result.body?.data)) {
    throw new UpstreamError('invalid_payload', 'Instagram response had no data array', measurements(result));
  }
  return result;
}

/** Carousels whose `children{...}` expansion did not come back get their children fetched one by one. */
async function fillMissingChildren(items, options, totals) {
  for (const item of items) {
    if (item?.media_type !== 'CAROUSEL_ALBUM' || Array.isArray(item.children?.data) || !item.id) continue;
    const res = await graphGet(`/${encodeURIComponent(item.id)}/children`, { fields: CHILD_FIELDS }, options);
    item.children = { data: res.body.data };
    totals.attempts += res.attempts;
    totals.latencyMs += res.latencyMs;
  }
}

/**
 * Fetches and normalises one page (25) of the account's latest media.
 * @param {{ accessToken: string, profile: object, deadline?: Date, retryDelayMs?: number, baseUrl?: string }} args
 *        baseUrl defaults to the versioned Graph base; tests point it at a local stub.
 * @returns {Promise<{ posts, skipped, partial, metrics: { endpoint, status, latencyMs, bytes, attempts } }>}
 *          metrics describe the /me/media call; attempts and latencyMs also include children fallbacks.
 */
export async function fetchLatest({ accessToken, profile, deadline, retryDelayMs, baseUrl = IG_GRAPH }) {
  const options = { accessToken, deadline, retryDelayMs, baseUrl };
  const main = await graphGet('/me/media', { fields: MEDIA_FIELDS, limit: PAGE_LIMIT }, options);
  const items = main.body.data;
  const totals = { attempts: main.attempts, latencyMs: main.latencyMs };
  await fillMissingChildren(items, options, totals);

  const normalised = items.map((item) => normalizeInstagramMedia(item, profile));
  const posts = normalised.filter(Boolean);
  return {
    posts,
    skipped: normalised.length - posts.length,
    partial: false,
    metrics: { endpoint: main.endpoint, status: main.status, latencyMs: totals.latencyMs, bytes: main.bytes, attempts: totals.attempts },
  };
}
