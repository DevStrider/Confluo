// Test helper: a stand-in for fetch() that answers from a URL → response map.
// No side effects at import time (node --test also loads this file).

/**
 * @param {Record<string, {status?: number, body?: any, text?: string} |
 *   ((url: string, init: object) => {status?: number, body?: any, text?: string})>} routes
 *   keyed by URL prefix; the longest matching prefix wins. `text` sends a raw (non-JSON) body.
 * @returns {Function & { calls: Array<{ url: string, init: object }> }}
 */
export function fakeFetch(routes) {
  const prefixes = Object.keys(routes).sort((a, b) => b.length - a.length);
  const fn = async (url, init = {}) => {
    const href = String(url);
    fn.calls.push({ url: href, init });
    const prefix = prefixes.find((p) => href.startsWith(p));
    if (!prefix) throw new TypeError('fetch failed'); // what real fetch does when offline
    const route = routes[prefix];
    const { status = 200, body, text } = typeof route === 'function' ? await route(href, init) : route;
    const payload = text !== undefined ? text : body === undefined ? '' : JSON.stringify(body);
    return new Response(status === 204 ? null : payload, { status });
  };
  fn.calls = [];
  return fn;
}
