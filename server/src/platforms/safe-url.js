// Platform data comes from the open internet (any Mastodon server can federate a
// post to us). Only http(s) URLs are ever stored or sent to the app, so a
// "javascript:" or "file:" link can never reach a tap target or image loader.

export function safeUrl(value) {
  if (typeof value !== 'string' || value === '') return null;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' || url.protocol === 'http:' ? url.toString() : null;
  } catch {
    return null;
  }
}
