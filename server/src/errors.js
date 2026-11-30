// The only error shape the app ever sees: { error: { code, message } }.
// Messages are fixed, user-safe strings; internals go to the (redacted) log.

export class ApiError extends Error {
  constructor(status, code, message, extra = {}) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.code = code;
    this.extra = extra; // additional safe fields, e.g. { retry_after_s: 12 }
  }
}

export function notFoundHandler(req, res) {
  res.status(404).json({ error: { code: 'not_found', message: 'Not found' } });
}

export function createErrorHandler(logger) {
  // Express recognises error middleware by its four parameters.
  // eslint-disable-next-line no-unused-vars
  return function errorHandler(err, req, res, next) {
    if (err instanceof ApiError) {
      return res.status(err.status).json({ error: { code: err.code, message: err.message, ...err.extra } });
    }
    if (err?.type === 'entity.too.large') {
      return res.status(413).json({ error: { code: 'payload_too_large', message: 'Request body is too large' } });
    }
    if (err?.type === 'entity.parse.failed') {
      return res.status(400).json({ error: { code: 'invalid_json', message: 'Request body is not valid JSON' } });
    }
    logger.error('unhandled error', { method: req.method, path: req.path, error: err });
    return res.status(500).json({ error: { code: 'internal', message: 'Something went wrong' } });
  };
}
