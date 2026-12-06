// Calls to the Tumblr API v2 (https://www.tumblr.com/docs/en/api/v2) with the user's OAuth2 token.
import { fetchJson } from '../../http/fetchJson.js';

const API = 'https://api.tumblr.com/v2';

export function createTumblrClient({ fetchFn }) {
  const get = async (token, path, params = {}) => {
    const url = new URL(`${API}${path}`);
    for (const [key, value] of Object.entries(params)) url.searchParams.set(key, String(value));
    const json = await fetchJson(fetchFn, url.toString(), {
      platform: 'tumblr',
      headers: { Authorization: `Bearer ${token}` },
    });
    return json.response; // Tumblr wraps every answer in { meta, response }
  };

  return {
    /** The logged-in user (their primary blog name). */
    async getUserInfo(token) {
      const { user } = await get(token, '/user/info');
      return { name: user.name };
    },

    /** Posts from blogs the user follows, newest first, in NPF (blocks) format. */
    async getDashboard(token, { limit = 20, offset = 0 } = {}) {
      const { posts } = await get(token, '/user/dashboard', { npf: true, limit, offset });
      return posts;
    },
  };
}
