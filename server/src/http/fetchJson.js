// Every call to Twitch and Tumblr goes through fetchJson, so timeouts and
// error handling are the same everywhere and never crash the server.

/** An error from a platform API. status is 0 when the platform could not be reached. */
export class ApiError extends Error {
  /**
   * @param {string} platform 'twitch' | 'tumblr'
   * @param {number} status HTTP status, or 0 for network errors and timeouts
   * @param {string} message
   */
  constructor(platform, status, message) {
    super(message);
    this.name = 'ApiError';
    this.platform = platform;
    this.status = status;
  }
}

/** Picks a readable message out of the different error bodies Twitch and Tumblr send. */
function errorMessage(body, status) {
  if (body && typeof body === 'object') {
    for (const candidate of [body.message, body.error_description, body.meta?.msg, body.error]) {
      if (typeof candidate === 'string' && candidate.trim()) return candidate;
    }
  }
  return `HTTP ${status}`;
}

/**
 * @param {typeof fetch} fetchFn real fetch, or a fake in tests
 * @param {string} url
 * @param {{ platform: string, method?: string, headers?: Record<string,string>, body?: string, timeoutMs?: number }} options
 * @returns {Promise<any>} the parsed JSON body (null for an empty body)
 */
export async function fetchJson(fetchFn, url, { platform, method = 'GET', headers = {}, body, timeoutMs = 10000 }) {
  let res;
  try {
    res = await fetchFn(url, {
      method,
      headers: { Accept: 'application/json', ...headers },
      body,
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch {
    // Offline, DNS failure, connection refused or timeout.
    throw new ApiError(platform, 0, `Could not reach ${platform}`);
  }

  let raw;
  try {
    raw = await res.text();
  } catch {
    // The connection dropped or the timeout fired while the body was downloading.
    throw new ApiError(platform, 0, `Could not reach ${platform}`);
  }
  let parsed = null;
  try {
    parsed = raw ? JSON.parse(raw) : null;
  } catch {
    parsed = null; // e.g. an HTML error page
  }

  if (!res.ok) throw new ApiError(platform, res.status, errorMessage(parsed, res.status));
  return parsed;
}
