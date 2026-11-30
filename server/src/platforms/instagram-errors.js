// Maps an Instagram/Graph API error response to one of our ERROR_CODES.
// Two error shapes exist: Graph errors {error:{type,code,...}} and the
// OAuth exchange shape {error_type, code, error_message}.
// Code 190 (invalid/expired token) and 4/17/32/613 (rate limits) come from the
// general Graph API docs; Phase 2 confirms them against the real API.

const RATE_LIMIT_CODES = new Set([4, 17, 32, 613]);

/** @returns {string|null} an ERROR_CODES value, or null if the response is not an error */
export function classifyInstagramError({ status, body }) {
  if (status >= 200 && status < 300) return null;
  if (status === 429) return 'rate_limited';
  const err = body?.error ?? body ?? {};
  const code = Number(err.code);
  const type = err.type ?? err.error_type;
  if (RATE_LIMIT_CODES.has(code)) return 'rate_limited';
  if (code === 190 || type === 'OAuthException' || status === 401) return 'auth_expired';
  return 'invalid_payload';
}
