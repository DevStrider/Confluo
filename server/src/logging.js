// Structured logger that can never leak credentials: every entry passes through
// redact(), which masks sensitive keys and strips query strings from URLs.

const SENSITIVE_KEY = /token|secret|code|password|authorization|handoff|state|cookie/i;
// All patterns run on text already truncated to MAX_TEXT, and none can backtrack
// heavily: each is a single character class or a bounded word followed by a separator.
const URL_IN_TEXT = /https?:\/\/[^\s"'<>]+/gi;
const MAX_TEXT = 4096;
const BEARER = /\bBearer\s{1,3}[A-Za-z0-9._~+/=-]+/g;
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

/**
 * Replaces the value after every sensitive "key=" / "key:" with [redacted].
 * Linear scan: for each ':' or '=', walk back over the whole key token (any length)
 * and, if the key looks sensitive, skip forward over the value.
 */
function redactPairs(str) {
  const isKeyChar = (c) => /[\w-]/.test(c);
  let out = '';
  let copied = 0;
  for (let i = 0; i < str.length; i += 1) {
    const ch = str[i];
    if ((ch !== ':' && ch !== '=') || i < copied) continue;
    let keyEnd = i;
    while (keyEnd > copied && keyEnd > i - 3 && /\s/.test(str[keyEnd - 1])) keyEnd -= 1;
    let keyStart = keyEnd;
    while (keyStart > copied && isKeyChar(str[keyStart - 1])) keyStart -= 1;
    if (keyStart === keyEnd || !SENSITIVE_KEY.test(str.slice(keyStart, keyEnd))) continue;
    let valueStart = i + 1;
    while (valueStart < str.length && valueStart < i + 4 && /\s/.test(str[valueStart])) valueStart += 1;
    let valueEnd = valueStart;
    const quote = str[valueStart];
    if (quote === '"' || quote === "'") {
      const close = str.indexOf(quote, valueStart + 1);
      valueEnd = close === -1 ? str.length : close + 1;
    } else {
      if (str.startsWith('Bearer ', valueStart)) valueEnd += 7;
      while (valueEnd < str.length && !/[\s,;&]/.test(str[valueEnd])) valueEnd += 1;
    }
    out += `${str.slice(copied, valueStart)}[redacted]`;
    copied = valueEnd;
    i = Math.max(i, valueEnd - 1);
  }
  return out + str.slice(copied);
}

/** Masks secrets inside free text: URL queries/userinfo, key=value pairs, bearer tokens. */
export function scrubText(text) {
  let str = String(text);
  const truncated = str.length > MAX_TEXT;
  if (truncated) str = str.slice(0, MAX_TEXT);
  str = redactPairs(str
    .replace(URL_IN_TEXT, (url) => sanitizeUrl(url))
    .replace(BEARER, 'Bearer [redacted]'));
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
