// Last middleware: anything a route throws ends up here as a JSON 500,
// so the app always gets {"error": "..."} instead of an HTML error page.

// eslint-disable-next-line no-unused-vars
export function errorHandler(err, req, res, next) {
  console.error(err);
  res.status(500).json({ error: 'Internal server error' });
}
