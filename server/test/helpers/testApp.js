// Test helper: the whole server with an in-memory database, stub platforms
// and a fake network.
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { createProviders } from '../../src/auth/providers.js';
import { createStateStore } from '../../src/auth/stateStore.js';
import { openDatabase } from '../../src/db/database.js';
import { getUserIdBySession, saveAccount } from '../../src/db/accountsRepo.js';
import { fakeFetch } from './fakeFetch.js';

export const TWITCH_TOKEN = 'https://id.twitch.tv/oauth2/token';
export const TUMBLR_TOKEN = 'https://api.tumblr.com/v2/oauth2/token';
const tokens = { body: { access_token: 'ACCESS', refresh_token: 'REFRESH', expires_in: 3600 } };

const config = {
  publicBaseUrl: 'http://localhost:3000',
  appScheme: 'confluo',
  twitch: { clientId: 'tw-id', clientSecret: 'tw-secret' },
  tumblr: { clientId: 'tb-id', clientSecret: 'tb-secret' },
};

export const stubSource = (platform, posts = [], id = '42') => ({
  platform,
  getProfile: async () => ({ platformUserId: id, username: `${platform}-user` }),
  fetchLatestPosts: async () => posts,
});

export const makePost = (platform, id, createdAt = '2026-12-01T00:00:00.000Z') => ({
  platform, platformPostId: id, kind: 'text', authorId: 'a', authorName: 'a', authorAvatarUrl: null,
  title: null, text: 't', postUrl: `https://x/${id}`, createdAt, media: [],
});

export async function testApp({ sources = {}, routes = {} } = {}) {
  const db = openDatabase(':memory:');
  const fetchFn = fakeFetch({ [TWITCH_TOKEN]: tokens, [TUMBLR_TOKEN]: tokens, ...routes });
  const allSources = { twitch: stubSource('twitch'), tumblr: stubSource('tumblr'), ...sources };
  const app = createApp({
    db, config, fetchFn, sources: allSources, providers: createProviders(config), stateStore: createStateStore(),
  });
  const { token } = (await request(app).post('/api/session')).body;
  const userId = getUserIdBySession(db, token);
  return {
    app, db, fetchFn, token, userId, sources: allSources,
    call: (method, path) => request(app)[method](path).set('Authorization', `Bearer ${token}`),
    link: (platform, extra = {}) =>
      saveAccount(db, userId, { platform, platformUserId: '42', username: `${platform}-user`, accessToken: 'SECRET-A', ...extra }),
  };
}
