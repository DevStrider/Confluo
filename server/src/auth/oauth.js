// The OAuth2 "authorization code" flow, shared by Twitch and Tumblr:
//   1. buildAuthorizeUrl: send the user's browser to the platform's login page
//   2. the platform redirects back to /auth/<platform>/callback?code=...
//   3. exchangeCode: our server swaps the code (+ client secret) for tokens
//   4. refreshAccessToken: later, swap the refresh token for a new access token
import { fetchJson } from '../http/fetchJson.js';

/** @param {import('./providers.js').Provider} provider */
export function buildAuthorizeUrl(provider, { redirectUri, state }) {
  const url = new URL(provider.authorizeUrl);
  url.search = new URLSearchParams({
    client_id: provider.clientId,
    redirect_uri: redirectUri,
    response_type: 'code',
    scope: provider.scopes.join(' '),
    state,
  }).toString();
  return url.toString();
}

/** Posts a form to the token endpoint (both platforms require form encoding, not JSON). */
async function requestTokens(provider, fields, fetchFn, now) {
  const json = await fetchJson(fetchFn, provider.tokenUrl, {
    platform: provider.name,
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      ...fields,
      client_id: provider.clientId,
      client_secret: provider.clientSecret,
    }).toString(),
  });
  return {
    accessToken: json.access_token,
    refreshToken: json.refresh_token ?? null,
    expiresAt: typeof json.expires_in === 'number' ? now + json.expires_in * 1000 : null,
  };
}

/** @returns {Promise<{ accessToken: string, refreshToken: string|null, expiresAt: number|null }>} */
export function exchangeCode(provider, { code, redirectUri, fetchFn, now = Date.now() }) {
  return requestTokens(provider, { grant_type: 'authorization_code', code, redirect_uri: redirectUri }, fetchFn, now);
}

/** Same shape as exchangeCode; keeps the old refresh token if the platform doesn't send a new one. */
export async function refreshAccessToken(provider, { refreshToken, fetchFn, now = Date.now() }) {
  const tokens = await requestTokens(
    provider,
    { grant_type: 'refresh_token', refresh_token: refreshToken },
    fetchFn,
    now,
  );
  return { ...tokens, refreshToken: tokens.refreshToken ?? refreshToken };
}
