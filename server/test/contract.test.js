import { test } from 'node:test';
import assert from 'node:assert/strict';
import { apiExamples, validate, SCHEMAS } from './support/contract.js';

test('API.md examples are valid JSON with required keys', () => {
  const examples = apiExamples();
  assert.ok(examples.length > 0, 'no examples found in docs/API.md');
  for (const { kind, json } of examples) {
    const value = JSON.parse(json);
    assert.deepEqual(validate(kind, value), [], `example ${kind} violates the contract`);
  }
});

test('API.md has an example for every top-level response kind', () => {
  const kinds = new Set(apiExamples().map((e) => e.kind));
  for (const kind of ['Health', 'Error', 'PairRequest', 'PairResponse', 'AccountsResponse', 'ConnectStartResponse',
    'ConnectCompleteRequest', 'ConnectCompleteResponse', 'RefreshResult', 'FeedPage', 'AuthorsResponse', 'Diagnostics']) {
    assert.ok(kinds.has(kind), `missing example for ${kind}`);
    assert.ok(SCHEMAS[kind]);
  }
});

test('every Diagnostics run has attempts', () => {
  for (const { kind, json } of apiExamples().filter((e) => e.kind === 'Diagnostics')) {
    for (const p of JSON.parse(json).platforms) for (const run of p.recent_runs) assert.ok('attempts' in run, kind);
  }
});

test('validate catches a missing key and a wrong type', () => {
  assert.deepEqual(validate('Health', { status: 'ok' }), ['Health.version: missing']);
  assert.deepEqual(validate('Health', { status: 'ok', version: 1 }), ['Health.version: expected string, got number']);
});
