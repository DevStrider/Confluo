import express from 'express';

import { errorHandler, notFound } from './middleware/errorHandler.js';
import { authRoutes } from './routes/authRoutes.js';
import { feedRoutes } from './routes/feedRoutes.js';
import { sessionRoutes } from './routes/sessionRoutes.js';

/**
 * Builds the Express app. Dependencies are passed in (not imported) so tests
 * can swap the database and the platform clients for fakes.
 *
 * @param {{ db, config, sources, providers, fetchFn, stateStore }} deps
 */
export function createApp(deps) {
  const app = express();
  app.use(express.json());

  app.get('/health', (req, res) => res.json({ ok: true }));
  app.use(sessionRoutes(deps));
  app.use(authRoutes(deps));
  app.use(feedRoutes(deps));

  app.use(notFound);
  app.use(errorHandler);
  return app;
}
