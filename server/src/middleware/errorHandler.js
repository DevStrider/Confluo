// Last middlewares: whatever goes wrong, the app gets {"error": "..."} as
// JSON, never an HTML error page.

export function notFound(req, res) {
  res.status(404).json({ error: 'Not found.' });
}

// eslint-disable-next-line no-unused-vars
export function errorHandler(err, req, res, next) {
  // Express marks malformed requests (e.g. broken JSON) with a 4xx status.
  if (err.status >= 400 && err.status < 500) return res.status(err.status).json({ error: 'Bad request.' });
  console.error(err);
  res.status(500).json({ error: 'Internal server error' });
}
