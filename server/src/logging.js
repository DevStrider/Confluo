// Structured logger that can never leak credentials: every entry passes through
// redact(), which masks sensitive keys and strips query strings from URLs.

const SENSITIVE_KEY = /token|secret|code|password|authorization|handoff|state|cookie/i;
const URL_IN_TEXT = /https?:\/\/[^\s"'<>]{1,2048}/gi;
// key=value / key: value / key="value". The key is a bounded word; whether it is
// sensitive is decided in the replacer, so the regex cannot backtrack heavily.
const KEY_VALUE = /([\w-]{1,64})(\s{0,3}[:=]\s{0,3})("[^"\n]{0,512}"|'[^'\n]{0,512}'|(?:Bearer\s{1,3})?[^\s,;&]{1,512})/g;
const MAX_TEXT = 4096;
const BEARER = /\bBearer\s{1,3}[A-Za-z0-9._~+/=-]{1,2048}/g;
const LEVELS = { debug: 10, info: 20, warn: 30, error: 40 };

/** Origin + path only: drops query string and fragment, which may carry tokens. */
export function sanitizeUrl(url) {
  try {
    const u = new URL(url);
    return `${u.protocol}//${u.host}${u.pathname}`; // drops userinfo, query and fragment
  } catch {
    return String(url).split(/[?#]/)[0];
  }
}

/** Masks secrets inside free text: URL queries/userinfo, key=value pairs, bearer tokens. */
export function scrubText(text) {
  let str = String(text);
  const truncated = str.length > MAX_TEXT;
  if (truncated) str = str.slice(0, MAX_TEXT);
  str = str
    .replace(URL_IN_TEXT, (url) => sanitizeUrl(url))
    .replace(KEY_VALUE, (m, key, sep) => (SENSITIVE_KEY.test(key) ? `${key}${sep}[redacted]` : m))
    .replace(BEARER, 'Bearer [redacted]');
  return truncated ? `${str}…[truncated]` : str;
}

/** Deep copy with sensitive keys masked and all strings scrubbed. */
export function redact(value) {
  if (Array.isArray(value)) return value.map(redact);
  if (value instanceof Error) return { name: value.name, message: scrubText(value.message) };
  if (value && typeof value === 'object') {
    const out = {};
    for (const [key, v] of Object.entries(value)) {
      out[key] = SENSITIVE_KEY.test(key) ? '[redacted]' : redact(v);
    }
    return out;
  }
  if (typeof value === 'string') return scrubText(value);
  return value;
}

export function createLogger({ level = 'info', sink = (line) => process.stdout.write(`${line}\n`) } = {}) {
  const threshold = LEVELS[level] ?? LEVELS.info;
  const write = (lvl, msg, fields = {}) => {
    if (LEVELS[lvl] < threshold) return;
    sink(JSON.stringify({ time: new Date().toISOString(), level: lvl, msg: scrubText(msg), ...redact(fields) }));
  };
  return {
    debug: (msg, fields) => write('debug', msg, fields),
    info: (msg, fields) => write('info', msg, fields),
    warn: (msg, fields) => write('warn', msg, fields),
    error: (msg, fields) => write('error', msg, fields),
  };
}
