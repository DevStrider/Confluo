// Shared test utilities: start an Express app on a random port, a controllable clock,
// and a logger that captures lines in memory.
import { createLogger } from '../src/logging.js';

export async function startTestServer(app) {
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const { port } = server.address();
  return {
    baseUrl: `http://127.0.0.1:${port}`,
    close: () => new Promise((resolve) => server.close(resolve)),
  };
}

export function fakeClock(iso = '2026-12-01T10:00:00.000Z') {
  let current = new Date(iso).getTime();
  return {
    now: () => new Date(current),
    advance: (ms) => { current += ms; },
  };
}

export function captureLogger() {
  const lines = [];
  const logger = createLogger({ level: 'debug', sink: (line) => lines.push(line) });
  return { logger, lines, text: () => lines.join('\n') };
}
