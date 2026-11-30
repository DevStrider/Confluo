// Mastodon OAuth 2.0 (confidential client + PKCE S256) and profile lookup.
// Docs: https://docs.joinmastodon.org/methods/apps/ and /methods/oauth/
import { httpRequest } from '../platforms/http.js';
import { UpstreamError } from '../platforms/errors.js';

/** Least privilege: read the home timeline + who the user is. */
export const MASTODON_SCOPES = 'read:statuses profile';

const base = (instance) => instance.replace(/\/+$/, '');

function failIfNotOk(result, what) {
  if (result.status >= 200 && result.status < 300 && result.body) return result.body;
  const code = result.status === 401 || result.status === 400 || result.status === 403 ? 'auth_expired'
    : result.status === 429 ? 'rate_limited' : 'invalid_payload';
  throw new UpstreamError(code, `Mastodon ${what} failed (HTTP ${result.status})`, {
    endpoint: result.endpoint, status: result.status, bytes: result.bytes, latencyMs: result.latencyMs, attempts: result.attempts,
  });
}

/** Registers Confluo as an app on the instance. Not retried (creates a new app each call). */
export async function registerApp({ instance, redirectUri }) {
  const result = await httpRequest({
    method: 'POST',
    url: `${base(instance)}/api/v1/apps`,
    json: { client_name: 'Confluo', redirect_uris: [redirectUri], scopes: MASTODON_SCOPES },
  });
  const body = failIfNotOk(result, 'app registration');
  if (!body.client_id || !body.client_secret) throw new UpstreamError('invalid_payload', 'Mastodon app registration returned no credentials');
  return { clientId: body.client_id, clientSecret: body.client_secret };
}

export function authorizeUrl({ instance, clientId, redirectUri, state, codeChallenge }) {
  const url = new URL(`${base(instance)}/oauth/authorize`);
  url.search = new URLSearchParams({
    response_type: 'code',
    client_id: clientId,
    redirect_uri: redirectUri,
    scope: MASTODON_SCOPES,
    state,
    code_challenge: codeChallenge,
    code_challenge_method: 'S256',
  }).toString();
  return url.toString();
}

/** Authorization code → access token. Codes are single-use, so this is NEVER retried. */
export async function exchangeCode({ instance, clientId, clientSecret, redirectUri, code, codeVerifier }) {
  const result = await httpRequest({
    method: 'POST',
    url: `${base(instance)}/oauth/token`,
    form: {
      grant_type: 'authorization_code', code, client_id: clientId, client_secret: clientSecret,
      redirect_uri: redirectUri, code_verifier: codeVerifier,
    },
    retries: 0,
  });
  const body = failIfNotOk(result, 'token exchange');
  if (!body.access_token) throw new UpstreamError('invalid_payload', 'Mastodon token response had no access_token');
  return { accessToken: body.access_token, scope: body.scope ?? null };
}

/** Who is logged in. Idempotent read, so one retry is allowed. */
export async function fetchProfile({ instance, accessToken, retryDelayMs, deadline }) {
  const result = await httpRequest({
    url: `${base(instance)}/api/v1/accounts/verify_credentials`,
    headers: { authorization: `Bearer ${accessToken}` },
    retries: 1, retryDelayMs, deadline,
  });
  const body = failIfNotOk(result, 'profile lookup');
  if (!body.id || !(body.username || body.acct)) throw new UpstreamError('invalid_payload', 'Mastodon profile response missing id/username');
  // The handle is always built from the host we actually contacted, never from a domain in the response.
  const host = new URL(base(instance)).hostname;
  const username = body.username || String(body.acct).split('@')[0];
  return {
    platformUserId: String(body.id),
    handle: `@${username}@${host}`,
    displayName: body.display_name || null,
    avatarUrl: body.avatar_static || body.avatar || null,
  };
}

/** Best effort: a failed revoke is logged, never thrown, so disconnect always succeeds locally. */
export async function revokeToken({ instance, clientId, clientSecret, token, logger }) {
  try {
    const result = await httpRequest({
      method: 'POST',
      url: `${base(instance)}/oauth/revoke`,
      form: { client_id: clientId, client_secret: clientSecret, token },
      retries: 0,
    });
    if (result.status !== 200) logger?.warn('mastodon revoke not confirmed', { status: result.status });
  } catch (err) {
    logger?.warn('mastodon revoke failed', { error: err });
  }
}

/** RFC 8414 metadata (Mastodon 4.3+): used to confirm PKCE and the profile scope. */
export async function fetchServerMetadata({ instance }) {
  const result = await httpRequest({ url: `${base(instance)}/.well-known/oauth-authorization-server`, retries: 1 });
  if (result.status !== 200 || !result.body) return { pkceS256: false, supportsProfileScope: false };
  return {
    pkceS256: (result.body.code_challenge_methods_supported ?? []).includes('S256'),
    supportsProfileScope: (result.body.scopes_supported ?? []).includes('profile'),
  };
}
