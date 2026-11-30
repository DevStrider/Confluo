import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const serverDir = join(dirname(fileURLToPath(import.meta.url)), '..');

function walk(dir) {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? walk(path) : [path];
  });
}

test('no secrets tracked', () => {
  const files = execFileSync('git', ['ls-files'], { cwd: serverDir, encoding: 'utf8' })
    .split('\n')
    .filter(Boolean);
  const offending = files.filter((f) => /(^|\/)\.env$|\.db(-wal|-shm)?$|Config\.xcconfig$/.test(f));
  assert.deepEqual(offending, []);
});

test('no template literal inside prepare(', () => {
  const offending = walk(join(serverDir, 'src'))
    .filter((f) => f.endsWith('.js'))
    .filter((f) => /prepare\(\s*`/.test(readFileSync(f, 'utf8')));
  assert.deepEqual(offending, []);
});
