// Express application wiring. createApp() builds the full app from its
// dependencies so tests can run it with in-memory databases and stubs.
import express from 'express';
import { pathToFileURL } from 'node:url';
import { createErrorHandler, notFoundHandler } from './errors.js';
import { createLogger } from './logging.js';
import { apiRouter } from './routes/api.js';
import { openDb, cleanupExpired } from './db/db.js';
import { mountConnectRoutes, oauthCallbackRouter } from './auth/connect.js';
import { mountRefreshRoutes } from './services/refresh.js';
import { feedRouter } from './routes/feed-routes.js';
import * as instagramPlatform from './platforms/instagram.js';
import * as mastodonPlatform from './platforms/mastodon.js';

const systemClock = { now: () => new Date() };

export const VERSION = '1.0.0';

const mountFeedRoutes = (router, deps) => router.use(feedRouter(deps));

/** Bare app with safe defaults; routes are added by the caller. */
export function createBaseApp() {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 'loopback'); // the tunnel connects from localhost
  app.use(express.json({ limit: '100kb' }));
  return app;
}

/** Must be called after all routes: JSON 404 and the safe error handler. */
export function installErrorHandling(app, { logger }) {
  app.use(notFoundHandler);
  app.use(createErrorHandler(logger));
  return app;
}

/**
 * @param {{ logger, db?, config?, oauth?, platforms?, clock? }} deps
 */
export function createApp(deps) {
  const full = { clock: systemClock, ...deps };
  const app = createBaseApp();
  app.get('/health', (req, res) => res.json({ status: 'ok', version: VERSION }));
  if (full.db) {
    app.use('/oauth', oauthCallbackRouter(full));
    app.use('/api', apiRouter({ ...full, extraRoutes: [mountConnectRoutes, mountRefreshRoutes, mountFeedRoutes, ...(full.extraRoutes ?? [])] }));
  }
  return installErrorHandling(app, full);
}

async function main() {
  const { default: dotenv } = await import('dotenv');
  dotenv.config({ quiet: true });
  const { loadConfig } = await import('./config.js');
  const config = loadConfig();
  const logger = createLogger({ level: config.logLevel });
  const db = openDb(config.dbPath);
  cleanupExpired(db);
  setInterval(() => cleanupExpired(db), 3600_000).unref();
  const platforms = { instagram: instagramPlatform, mastodon: mastodonPlatform };
  const app = createApp({ config, logger, db, platforms });
  app.listen(config.port, () => logger.info('listening', { port: config.port, publicUrl: config.publicUrl }));
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main().catch((err) => {
    console.error(`Failed to start: ${err.message}`);
    process.exit(1);
  });
}
