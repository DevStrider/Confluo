// Turns Mastodon's sanitised status HTML into plain text for the app.
// Mastodon only sends a small tag set (p, br, span, a, lists, blockquote, ...).
// Rules: a paragraph break becomes a blank line, <br> a newline, list items go
// on their own line, span.invisible (hidden URL parts) is dropped, span.ellipsis
// ends with "…", entities are decoded, and mentions/hashtags stay as their text.
// We use htmlparser2 (a streaming tokenizer) rather than regexes, so nesting and
// entities are handled correctly and any Unicode text (Arabic, emoji) passes
// through untouched.
import { Parser } from 'htmlparser2';

const PARAGRAPH_TAGS = new Set(['p', 'blockquote', 'pre', 'ul', 'ol']);
const LINE_TAGS = new Set(['li']);

/** 'invisible' | 'ellipsis' | null, from a span's class list. */
function spanKind(className = '') {
  const classes = className.split(/\s+/);
  if (classes.includes('invisible')) return 'invisible';
  if (classes.includes('ellipsis')) return 'ellipsis';
  return null;
}

/** Appends a separator unless the text is empty or already ends with it. */
function ensureBreak(text, separator) {
  if (text === '' || text.endsWith(separator)) return text;
  return text.replace(/\n*$/, '') + separator;
}

/** @param {string} html Mastodon `content` @returns {string} trimmed plain text */
export function htmlToText(html) {
  if (!html) return '';
  let out = '';
  const spans = []; // one entry per open <span>: its kind, so nesting is tracked
  const hidden = () => spans.includes('invisible');

  const parser = new Parser({
    onopentag(name, attrs) {
      if (name === 'br') out += '\n';
      else if (PARAGRAPH_TAGS.has(name)) out = ensureBreak(out, '\n\n');
      else if (LINE_TAGS.has(name)) out = ensureBreak(out, '\n');
      else if (name === 'span') spans.push(spanKind(attrs.class));
    },
    ontext(text) {
      if (!hidden()) out += text;
    },
    onclosetag(name) {
      if (name !== 'span') return;
      if (spans.pop() === 'ellipsis' && !hidden()) out += '…';
    },
  }, { decodeEntities: true });

  parser.write(html);
  parser.end();
  return out.trim();
}
