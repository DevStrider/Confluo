// Instagram API with Instagram Login ("Business Login for Instagram").
// Docs: developers.facebook.com/docs/instagram-platform/instagram-api-with-instagram-login/
// Flow: authorize → short-lived token (1 h) → long-lived token (60 days) → refresh.
import { httpRequest } from '../platforms/http.js';
import { UpstreamError } from '../platforms/errors.js';
import { classifyInstagramError } from '../platforms/instagram-errors.js';

export const IG_API_VERSION = 'v27.0';
export const IG_GRAPH = `https://graph.instagram.com/${IG_API_VERSION}`;
export const IG_SCOPES = 'instagram_business_basic';

const DEFAULT_URLS = {
  authorize: 'https://www.instagram.com',
  api: 'https://api.instagram.com',
  graph: 'https://graph.instagram.com', // token endpoints are unversioned in the docs
};
const HOUR = 3600_000;

function check(result, what) {
  const code = classifyInstagramError(result);
  if (code === null && result.body) return result.body;
  throw new UpstreamError(code ?? 'invalid_payload', `Instagram ${what} failed (HTTP ${result.status})`, {
    endpoint: result.endpoint, status: result.status, bytes: result.bytes, latencyMs: result.latencyMs, attempts: result.attempts,
  });
}

export function authorizeUrl({ appId, redirectUri, state, baseUrls = DEFAULT_URLS }) {
  const url = new URL(`${baseUrls.authorize}/oauth/authorize`);
  url.search = new URLSearchParams({
    client_id: appId, redirect_uri: redirectUri, response_type: 'code', scope: IG_SCOPES, state,
  }).toString();
  return url.toString();
}

/** Instagram appends "#_" to the code in the redirect; it is not part of the code. */
export function cleanCode(raw) {
  return String(raw ?? '').replace(/#_$/, '');
}

/** Code → short-lived token. Codes are single-use (1 h), so this is NEVER retried. */
export async function exchangeCode({ appId, appSecret, redirectUri, code, baseUrls = DEFAULT_URLS }) {
  const result = await httpRequest({
    method: 'POST',
    url: `${baseUrls.api}/oauth/access_token`,
    form: { client_id: appId, client_secret: appSecret, grant_type: 'authorization_code', redirect_uri: redirectUri, code },
    retries: 0,
  });
  const body = check(result, 'code exchange');
  const data = Array.isArray(body.data) ? body.data[0] : body; // docs show {data:[…]}; accept the flat shape too
  if (!data?.access_token) throw new UpstreamError('invalid_payload', 'Instagram code exchange returned no token');
  return { shortToken: data.access_token, userId: String(data.user_id) };
}

/** Short-lived → long-lived (≈60 days). Server-side only, not retried. */
export async function exchangeLongLived({ appSecret, shortToken, now = new Date(), baseUrls = DEFAULT_URLS }) {
  const url = new URL(`${baseUrls.graph}/access_token`);
  url.search = new URLSearchParams({ grant_type: 'ig_exchange_token', client_secret: appSecret, access_token: shortToken }).toString();
  const body = check(await httpRequest({ url: url.toString(), retries: 0 }), 'long-lived token exchange');
  if (!body.access_token) throw new UpstreamError('invalid_payload', 'Instagram long-lived exchange returned no token');
  return { accessToken: body.access_token, expiresAt: new Date(now.getTime() + Number(body.expires_in) * 1000) };
}

/** Extends a long-lived token by another 60 days. Not retried. */
export async function refreshLongLived({ accessToken, now = new Date(), baseUrls = DEFAULT_URLS, deadline }) {
  const url = new URL(`${baseUrls.graph}/refresh_access_token`);
  url.search = new URLSearchParams({ grant_type: 'ig_refresh_token', access_token: accessToken }).toString();
  const body = check(await httpRequest({ url: url.toString(), retries: 0, deadline }), 'token refresh');
  if (!body.access_token) throw new UpstreamError('invalid_payload', 'Instagram token refresh returned no token');
  return { accessToken: body.access_token, expiresAt: new Date(now.getTime() + Number(body.expires_in) * 1000) };
}

/** The logged-in professional account. Idempotent read: one retry allowed. */
export async function fetchProfile({ accessToken, baseUrls, retryDelayMs, deadline }) {
  const graph = baseUrls ? baseUrls.graph : IG_GRAPH;
  const url = new URL(`${graph}/me`);
  url.search = new URLSearchParams({ fields: 'user_id,username,name,account_type,profile_picture_url', access_token: accessToken }).toString();
  const body = check(await httpRequest({ url: url.toString(), retries: 1, retryDelayMs, deadline }), 'profile lookup');
  if (!body.user_id || !body.username) throw new UpstreamError('invalid_payload', 'Instagram profile missing user_id/username');
  return {
    platformUserId: String(body.user_id),
    handle: body.username,
    displayName: body.name || null,
    avatarUrl: body.profile_picture_url || null,
  };
}

/** Refresh when the token is at least 24 h old (API rule) and expires within 7 days, and isn't already expired. */
export function shouldRefresh({ issuedAt, expiresAt, now }) {
  if (!expiresAt) return false;
  const age = now - issuedAt;
  const left = expiresAt - now;
  return age >= 24 * HOUR && left > 0 && left <= 7 * 24 * HOUR;
}
