// Test helper: loads a JSON fixture from test/fixtures/<path>.
import { readFileSync } from 'node:fs';

export const fixture = (path) => JSON.parse(readFileSync(new URL(`../fixtures/${path}`, import.meta.url), 'utf8'));
