// Finds credential-shaped values in text (fixtures, docs, logs) while accepting
// the placeholders we use on purpose (REDACTED, example…, *.invalid, test-…).

const PLACEHOLDER = /^(REDACTED|<redacted>|\[redacted\])$|example|\.invalid|^test-|^your-|^<[^>]+>$/i;

const RULES = [
  { re: /\b(?:IGA|EAA)[A-Za-z0-9_-]{30,}/g, reason: 'Meta/Instagram access token', value: (m) => m[0] },
  {
    re: /"(access_token|refresh_token|session_token|client_secret|app_secret|code|handoff)"\s*:\s*"([^"\n]*)"/gi,
    reason: 'credential-like JSON value',
    value: (m) => m[2],
    minLength: 16,
  },
  { re: /\bBearer\s+([A-Za-z0-9._~+/=-]{20,})/g, reason: 'bearer token', value: (m) => m[1] },
  { re: /^(?:IG_APP_SECRET|TOKEN_KEY)=(.{8,})$/gm, reason: 'secret in env file', value: (m) => m[1] },
];

/** @returns {Array<{ match: string, reason: string }>} */
export function findSecrets(text) {
  const found = [];
  for (const rule of RULES) {
    for (const m of String(text).matchAll(rule.re)) {
      const value = rule.value(m);
      if (PLACEHOLDER.test(value)) continue;
      if (/^[a-z]+(_[a-z]+)*$/.test(value)) continue; // snake_case words such as error codes
      if (rule.minLength && value.length < rule.minLength) continue;
      found.push({ match: `${value.slice(0, 6)}…`, reason: rule.reason });
    }
  }
  return found;
}
