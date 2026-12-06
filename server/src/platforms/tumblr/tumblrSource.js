// Tumblr behind the same interface as the Twitch source:
//   getProfile(token)              → who logged in
//   fetchLatestPosts(token, acc)   → their latest dashboard posts, normalized
import { createTumblrClient } from './tumblrClient.js';
import { mapTumblrPost } from './tumblrMapper.js';

const PAGE_SIZE = 20; // Tumblr's maximum per request
const PAGES = 2;

export function createTumblrSource({ fetchFn }) {
  const client = createTumblrClient({ fetchFn });

  return {
    platform: 'tumblr',

    async getProfile(token) {
      const { name } = await client.getUserInfo(token);
      return { platformUserId: name, username: name };
    },

    // eslint-disable-next-line no-unused-vars
    async fetchLatestPosts(token, account) {
      const raw = [];
      for (let i = 0; i < PAGES; i++) {
        try {
          raw.push(...(await client.getDashboard(token, { limit: PAGE_SIZE, offset: i * PAGE_SIZE })));
        } catch (err) {
          if (i === 0) throw err; // nothing to show at all
          break; // keep what page 1 gave us
        }
      }

      const byId = new Map();
      for (const post of raw) {
        try {
          const p = mapTumblrPost(post);
          if (!byId.has(p.platformPostId)) byId.set(p.platformPostId, p);
        } catch {
          // One odd post should not hide the rest of the dashboard.
        }
      }
      return [...byId.values()];
    },
  };
}
