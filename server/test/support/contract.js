// The API contract as data: required keys (and their JSON types) for every
// object kind in docs/API.md. Used to validate the examples in API.md and,
// from Task 13 on, real responses from the running app.
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const T = { s: 'string', n: 'number', b: 'boolean', o: 'object', a: 'array' };
// "?" suffix = nullable.
export const SCHEMAS = {
  Error: { error: 'o' },
  ErrorBody: { code: 's', message: 's' },
  Account: { platform: 's', handle: 's', display_name: 's?', avatar_url: 's?', status: 's', last_synced_at: 's?', token_expires_at: 's?' },
  Author: { id: 's', handle: 's', name: 's?', avatar_url: 's?' },
  Media: { type: 's', url: 's?', preview_url: 's?', alt_text: 's?' },
  Post: {
    id: 's', platform: 's', platform_post_id: 's', author: 'o', text: 's?', content_warning: 's?',
    sensitive: 'b', boosted_by: 's?', permalink: 's?', created_at: 's', edited_at: 's?', media: 'a',
  },
  FeedPage: { posts: 'a', next_cursor: 's?' },
  PlatformRefresh: {
    platform: 's', outcome: 's', fetched: 'n', inserted: 'n', updated: 'n', skipped: 'n', attempts: 'n?',
    http_status: 'n?', latency_ms: 'n?', response_bytes: 'n?', error: 'o?',
  },
  RefreshResult: { started_at: 's', finished_at: 's', platforms: 'a' },
  SyncRun: {
    started_at: 's', endpoint: 's?', outcome: 's', attempts: 'n?', http_status: 'n?', latency_ms: 'n?',
    response_bytes: 'n?', fetched: 'n?', inserted: 'n?', updated: 'n?', skipped: 'n?', error: 'o?',
  },
  PlatformDiagnostics: { platform: 's', connected: 'b', status: 's?', last_synced_at: 's?', recent_runs: 'a' },
  DbDiagnostics: { total_posts: 'n', posts_by_platform: 'o', journal_mode: 's', foreign_keys: 'b' },
  Diagnostics: { server_time: 's', db: 'o', platforms: 'a' },
  PairRequest: { code: 's', device_name: 's' },
  PairResponse: { session_token: 's', expires_at: 's' },
  ConnectStartResponse: { authorize_url: 's' },
  ConnectCompleteRequest: { handoff: 's' },
  ConnectCompleteResponse: { account: 'o', replaced_previous: 'b' },
  AccountsResponse: { accounts: 'a' },
  AuthorEntry: { platform: 's', author_id: 's', handle: 's', name: 's?', avatar_url: 's?', post_count: 'n' },
  AuthorsResponse: { authors: 'a' },
  Health: { status: 's', version: 's' },
};

// Nested objects/arrays validated recursively.
const NESTED = {
  Error: { error: 'ErrorBody' },
  Post: { author: 'Author', media: ['Media'] },
  FeedPage: { posts: ['Post'] },
  RefreshResult: { platforms: ['PlatformRefresh'] },
  PlatformRefresh: { error: 'ErrorBody' },
  SyncRun: { error: 'ErrorBody' },
  Diagnostics: { db: 'DbDiagnostics', platforms: ['PlatformDiagnostics'] },
  PlatformDiagnostics: { recent_runs: ['SyncRun'] },
  ConnectCompleteResponse: { account: 'Account' },
  AccountsResponse: { accounts: ['Account'] },
  AuthorsResponse: { authors: ['AuthorEntry'] },
};

function typeOf(v) {
  if (v === null) return 'null';
  if (Array.isArray(v)) return 'array';
  return typeof v;
}

/** Returns a list of problems ([] = valid). Extra keys are reported too, to keep the contract exact. */
export function validate(kind, value, path = kind) {
  const schema = SCHEMAS[kind];
  if (!schema) return [`${path}: unknown kind ${kind}`];
  if (typeOf(value) !== 'object') return [`${path}: expected object`];
  const problems = [];
  for (const [key, spec] of Object.entries(schema)) {
    const nullable = spec.endsWith('?');
    const want = T[spec.replace('?', '')];
    if (!(key in value)) { problems.push(`${path}.${key}: missing`); continue; }
    const got = typeOf(value[key]);
    if (got === 'null' && nullable) continue;
    if (got !== want) { problems.push(`${path}.${key}: expected ${want}${nullable ? '|null' : ''}, got ${got}`); continue; }
    const nested = NESTED[kind]?.[key];
    if (Array.isArray(nested)) value[key].forEach((item, i) => problems.push(...validate(nested[0], item, `${path}.${key}[${i}]`)));
    else if (nested) problems.push(...validate(nested, value[key], `${path}.${key}`));
  }
  for (const key of Object.keys(value)) if (!(key in schema)) problems.push(`${path}.${key}: not in contract`);
  return problems;
}

/** Every `<!-- example: Kind -->` followed by a ```json block in docs/API.md. */
export function apiExamples() {
  const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
  const md = readFileSync(join(root, 'docs', 'API.md'), 'utf8');
  const re = /<!--\s*example:\s*(\w+)\s*-->\s*```json\n([\s\S]*?)```/g;
  return [...md.matchAll(re)].map((m) => ({ kind: m[1], json: m[2] }));
}
