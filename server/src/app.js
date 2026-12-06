import express from 'express';

import { errorHandler } from './middleware/errorHandler.js';

/**
 * Builds the Express app. Dependencies are passed in (not imported) so tests
 * can swap the database and the platform clients for fakes.
 *
 * @param {{ db?, config?, sources?, providers?, fetchFn?, stateStore? }} deps
 */
// eslint-disable-next-line no-unused-vars
export function createApp(deps) {
  const app = express();
  app.use(express.json());

  app.get('/health', (req, res) => res.json({ ok: true }));

  // Routers for sessions, OAuth and the feed are mounted here in Task 8.

  app.use(errorHandler);
  return app;
}
