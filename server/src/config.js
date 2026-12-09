// Reads the server's settings from environment variables (loaded from
// server/.env by `node --env-file=.env`). Secrets never live in the code:
// only their names do.

const REQUIRED = ['TWITCH_CLIENT_ID', 'TWITCH_CLIENT_SECRET', 'TUMBLR_CLIENT_ID', 'TUMBLR_CLIENT_SECRET'];

const DEFAULTS = {
  PORT: '3000',
  PUBLIC_BASE_URL: 'http://localhost:3000',
  APP_SCHEME: 'confluo',
  DB_PATH: './confluo.db',
};

/**
 * @param {Record<string, string | undefined>} env usually process.env
 * @param {string[]} args command line arguments; --phone lets other devices connect
 * @returns {{ port: number, host: string | undefined, publicBaseUrl: string, appScheme: string, dbPath: string,
 *   twitch: { clientId: string, clientSecret: string },
 *   tumblr: { clientId: string, clientSecret: string } }}
 */
export function loadConfig(env, args = []) {
  // An empty value (KEY= in .env) counts as missing.
  const missing = REQUIRED.filter((key) => !env[key]?.trim());
  if (missing.length > 0) {
    throw new Error(
      `Missing settings in server/.env: ${missing.join(', ')}. ` +
        'Copy server/.env.example to server/.env and fill them in.',
    );
  }

  const value = (key) => env[key]?.trim() || DEFAULTS[key];
  const port = Number(value('PORT'));
  if (!Number.isInteger(port) || port <= 0) {
    throw new Error(`PORT must be a positive whole number, got "${env.PORT}".`);
  }

  return {
    port,
    // Only this computer can connect (simulators and ngrok count as local).
    // Phone mode (no host) also lets in everyone on the same Wi-Fi.
    host: args.includes('--phone') ? undefined : '127.0.0.1',
    publicBaseUrl: value('PUBLIC_BASE_URL').replace(/\/+$/, ''),
    appScheme: value('APP_SCHEME'),
    dbPath: value('DB_PATH'),
    twitch: { clientId: env.TWITCH_CLIENT_ID.trim(), clientSecret: env.TWITCH_CLIENT_SECRET.trim() },
    tumblr: { clientId: env.TUMBLR_CLIENT_ID.trim(), clientSecret: env.TUMBLR_CLIENT_SECRET.trim() },
  };
}
