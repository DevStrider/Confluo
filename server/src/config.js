// Reads and validates the backend configuration from environment variables.
// The server refuses to start with missing or unsafe values, and error
// messages name the offending keys without ever printing their values.

export class ConfigError extends Error {
  constructor(message) {
    super(message);
    this.name = 'ConfigError';
  }
}

const REQUIRED = ['IG_APP_ID', 'IG_APP_SECRET', 'MASTODON_INSTANCE', 'PUBLIC_URL', 'PORT', 'DB_PATH'];

function httpsUrl(env, key, problems) {
  try {
    const url = new URL(env[key]);
    if (url.protocol !== 'https:') problems.push(`${key} must be an https:// URL`);
    return url.toString().replace(/\/+$/, '');
  } catch {
    problems.push(`${key} must be a valid URL`);
    return null;
  }
}

/**
 * @param {Record<string, string|undefined>} env
 * @returns {{ igAppId: string, igAppSecret: string, mastodonInstance: string,
 *             publicUrl: string, port: number, dbPath: string, logLevel: string }}
 */
export function loadConfig(env = process.env) {
  const missing = REQUIRED.filter((key) => !env[key] || !String(env[key]).trim());
  if (missing.length > 0) {
    throw new ConfigError(`Missing required configuration: ${missing.join(', ')}`);
  }

  const problems = [];
  const publicUrl = httpsUrl(env, 'PUBLIC_URL', problems);
  const mastodonInstance = httpsUrl(env, 'MASTODON_INSTANCE', problems);
  const port = Number(env.PORT);
  if (!Number.isInteger(port) || port < 1 || port > 65535) problems.push('PORT must be an integer 1-65535');
  if (problems.length > 0) throw new ConfigError(`Invalid configuration: ${problems.join('; ')}`);

  return {
    igAppId: env.IG_APP_ID.trim(),
    igAppSecret: env.IG_APP_SECRET.trim(),
    mastodonInstance,
    publicUrl,
    port,
    dbPath: env.DB_PATH.trim(),
    logLevel: (env.LOG_LEVEL || 'info').trim(),
  };
}
