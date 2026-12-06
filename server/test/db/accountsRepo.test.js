import { test } from 'node:test';
import assert from 'node:assert/strict';
import { openDatabase } from '../../src/db/database.js';
import {
  createSession,
  getUserIdBySession,
  saveAccount,
  getAccounts,
  updateTokens,
  deleteAccount,
} from '../../src/db/accountsRepo.js';
import { upsertPosts, queryFeed } from '../../src/db/postsRepo.js';

const twitch = {
  platform: 'twitch',
  platformUserId: '42',
  username: 'zoro',
  accessToken: 'A1',
  refreshToken: 'R1',
  expiresAt: 1000,
};

test('session resolves to its user; unknown token → null', () => {
  const db = openDatabase(':memory:');
  const token = createSession(db);
  assert.match(token, /^[0-9a-f]{64}$/);
  assert.equal(typeof getUserIdBySession(db, token), 'number');
  assert.equal(getUserIdBySession(db, 'nope'), null);
  assert.notEqual(getUserIdBySession(db, createSession(db)), getUserIdBySession(db, token));
});

test('saveAccount twice for same platform updates instead of adding', () => {
  const db = openDatabase(':memory:');
  const uid = getUserIdBySession(db, createSession(db));
  saveAccount(db, uid, twitch);
  saveAccount(db, uid, { ...twitch, username: 'zoro2', accessToken: 'A2' });
  const accounts = getAccounts(db, uid);
  assert.equal(accounts.length, 1);
  assert.deepEqual(accounts[0], {
    id: accounts[0].id,
    platform: 'twitch',
    platformUserId: '42',
    username: 'zoro2',
    accessToken: 'A2',
    refreshToken: 'R1',
    expiresAt: 1000,
  });
});

test('updateTokens changes only the tokens', () => {
  const db = openDatabase(':memory:');
  const uid = getUserIdBySession(db, createSession(db));
  saveAccount(db, uid, twitch);
  const [acc] = getAccounts(db, uid);
  updateTokens(db, acc.id, { accessToken: 'NEW', refreshToken: 'R2', expiresAt: 5000 });
  const [after] = getAccounts(db, uid);
  assert.equal(after.accessToken, 'NEW');
  assert.equal(after.refreshToken, 'R2');
  assert.equal(after.expiresAt, 5000);
  assert.equal(after.username, 'zoro');
});

test("deleteAccount removes the account and that platform's user_posts", () => {
  const db = openDatabase(':memory:');
  const uid = getUserIdBySession(db, createSession(db));
  saveAccount(db, uid, twitch);
  saveAccount(db, uid, { ...twitch, platform: 'tumblr', platformUserId: 'luffy', username: 'luffy' });
  const base = {
    kind: 'text',
    authorId: 'x',
    authorName: 'x',
    authorAvatarUrl: null,
    title: null,
    text: 't',
    postUrl: 'https://x',
    createdAt: '2026-12-01T00:00:00.000Z',
    media: [],
  };
  upsertPosts(db, uid, [
    { ...base, platform: 'twitch', platformPostId: 'vod:1' },
    { ...base, platform: 'tumblr', platformPostId: '9' },
  ]);
  deleteAccount(db, uid, 'twitch');
  assert.deepEqual(
    getAccounts(db, uid).map((a) => a.platform),
    ['tumblr'],
  );
  assert.deepEqual(
    queryFeed(db, uid, {}).map((p) => p.platform),
    ['tumblr'],
  );
});
