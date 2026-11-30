// The one function the backend uses to call Instagram and Mastodon.
// It measures every call (status, latency, bytes, attempts), enforces timeouts
// and an optional overall deadline, and retries ONLY when the caller asks:
// single-use operations such as OAuth code exchanges must pass retries: 0.
import { UpstreamError } from './errors.js';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** "GET host/path" – never includes the query string, which may carry tokens. */
export function endpointLabel(method, url) {
  const u = new URL(url);
  return `${method.toUpperCase()} ${u.host}${u.pathname}`;
}

function encodeBody({ form, json, headers }) {
  if (form) return { body: new URLSearchParams(form).toString(), headers: { 'content-type': 'application/x-www-form-urlencoded', ...headers } };
  if (json !== undefined) return { body: JSON.stringify(json), headers: { 'content-type': 'application/json', ...headers } };
  return { body: undefined, headers };
}

/**
 * @returns {Promise<{ status:number, headers:Headers, body:any|null, bytes:number,
 *                     latencyMs:number, attempts:number, endpoint:string }>}
 * Throws UpstreamError (timeout | network | upstream_error) when no usable answer arrives.
 * 4xx responses are returned, not thrown: the platform module decides what they mean.
 */
export async function httpRequest({
  method = 'GET', url, headers = {}, form, json, timeoutMs = 10_000, retries = 0, retryDelayMs = 1000, deadline,
}) {
  const endpoint = endpointLabel(method, url);
  const encoded = encodeBody({ form, json, headers: { accept: 'application/json', ...headers } });
  const started = performance.now();
  const elapsed = () => Math.round(performance.now() - started);
  const remaining = () => (deadline ? deadline.getTime() - Date.now() : Infinity);

  let attempts = 0;
  let lastError;
  for (let attempt = 0; attempt <= retries; attempt += 1) {
    if (attempt > 0) {
      if (remaining() <= retryDelayMs) break; // a retry would run past the deadline
      await sleep(retryDelayMs);
    }
    const budget = Math.min(timeoutMs, remaining());
    if (budget <= 0) break;
    attempts += 1;
    try {
      const res = await fetch(url, { method, headers: encoded.headers, body: encoded.body, signal: AbortSignal.timeout(budget) });
      const buffer = Buffer.from(await res.arrayBuffer());
      let body = null;
      try { body = buffer.length ? JSON.parse(buffer.toString('utf8')) : null; } catch { body = null; }
      const result = { status: res.status, headers: res.headers, body, bytes: buffer.length, latencyMs: elapsed(), attempts, endpoint };
      if (res.status >= 500) {
        lastError = new UpstreamError('upstream_error', `Platform returned HTTP ${res.status}`, { endpoint, status: res.status, bytes: buffer.length });
        continue;
      }
      return result;
    } catch (err) {
      const timedOut = err?.name === 'TimeoutError' || err?.name === 'AbortError';
      lastError = new UpstreamError(timedOut ? 'timeout' : 'network', timedOut ? 'Platform did not respond in time' : 'Could not reach the platform', { endpoint });
    }
  }
  if (!lastError) lastError = new UpstreamError('timeout', 'Refresh time budget exhausted', { endpoint });
  lastError.attempts = attempts;
  lastError.latencyMs = elapsed();
  throw lastError;
}
