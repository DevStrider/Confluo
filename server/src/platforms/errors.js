// Error vocabulary for talking to Instagram and Mastodon. Every failure of a
// platform call ends up as one of these codes in refresh results and diagnostics.

export const ERROR_CODES = Object.freeze({
  timeout: 'timeout',                 // no answer within the per-request timeout or the refresh deadline
  network: 'network',                 // DNS / TCP / TLS failure
  auth_expired: 'auth_expired',       // token invalid, expired or revoked
  rate_limited: 'rate_limited',       // platform rate limit reached
  partial: 'partial',                 // Mastodon 206: home feed regenerating
  upstream_error: 'upstream_error',   // platform 5xx
  invalid_payload: 'invalid_payload', // response not in the expected shape
  account_changed: 'account_changed', // account disconnected/replaced during a refresh
});

export class UpstreamError extends Error {
  /**
   * @param {string} code one of ERROR_CODES
   * @param {{ endpoint?: string, status?: number, latencyMs?: number, bytes?: number,
   *           attempts?: number, resetAt?: Date }} details
   */
  constructor(code, message, details = {}) {
    super(message);
    this.name = 'UpstreamError';
    this.code = code;
    Object.assign(this, details);
  }
}
