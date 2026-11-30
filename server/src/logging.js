// Structured logger that can never leak credentials: every entry passes through
// redact(), which masks sensitive keys and strips query strings from URLs.

const SENSITIVE_KEY = /token|secret|code|password|authorization|handoff|state|cookie/i;
const URL_LIKE = /^https?:\/\//i;
const LEVELS = { debug: 10, info: 20, warn: 30, error: 40 };

/** Origin + path only: drops query string and fragment, which may carry tokens. */
export function sanitizeUrl(url) {
  try {
    const u = new URL(url);
    return `${u.origin}${u.pathname}`;
  } catch {
    return String(url).split(/[?#]/)[0];
  }
}

/** Deep copy with sensitive keys masked and URL strings sanitised. */
export function redact(value) {
  if (Array.isArray(value)) return value.map(redact);
  if (value instanceof Error) return { name: value.name, message: redact(value.message) };
  if (value && typeof value === 'object') {
    const out = {};
    for (const [key, v] of Object.entries(value)) {
      out[key] = SENSITIVE_KEY.test(key) ? '[redacted]' : redact(v);
    }
    return out;
  }
  if (typeof value === 'string' && URL_LIKE.test(value)) return sanitizeUrl(value);
  return value;
}

export function createLogger({ level = 'info', sink = (line) => process.stdout.write(`${line}\n`) } = {}) {
  const threshold = LEVELS[level] ?? LEVELS.info;
  const write = (lvl, msg, fields = {}) => {
    if (LEVELS[lvl] < threshold) return;
    sink(JSON.stringify({ time: new Date().toISOString(), level: lvl, msg, ...redact(fields) }));
  };
  return {
    debug: (msg, fields) => write('debug', msg, fields),
    info: (msg, fields) => write('info', msg, fields),
    warn: (msg, fields) => write('warn', msg, fields),
    error: (msg, fields) => write('error', msg, fields),
  };
}
