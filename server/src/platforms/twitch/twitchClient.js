// Calls to the Twitch Helix API (https://dev.twitch.tv/docs/api/reference).
// Every request carries the user's token and our app's Client-Id.
import { fetchJson } from '../../http/fetchJson.js';

const HELIX = 'https://api.twitch.tv/helix';

export function createTwitchClient({ clientId, fetchFn }) {
  const get = (token, path, params = []) => {
    const url = new URL(`${HELIX}${path}`);
    for (const [key, value] of params) url.searchParams.append(key, String(value));
    return fetchJson(fetchFn, url.toString(), {
      platform: 'twitch',
      headers: { Authorization: `Bearer ${token}`, 'Client-Id': clientId },
    });
  };

  return {
    /** The user the token belongs to. */
    async getMe(token) {
      const { data } = await get(token, '/users');
      const u = data[0];
      return { id: u.id, login: u.login, displayName: u.display_name, profileImageUrl: u.profile_image_url };
    },

    /** Display names and avatars for up to 100 user ids. */
    async getUsers(token, ids) {
      const users = new Map();
      if (ids.length === 0) return users;
      const { data } = await get(
        token,
        '/users',
        ids.slice(0, 100).map((id) => ['id', id]),
      );
      for (const u of data) users.set(u.id, { displayName: u.display_name, profileImageUrl: u.profile_image_url });
      return users;
    },

    /** Channels the user follows, most recently followed first. Needs scope user:read:follows. */
    async getFollowedChannels(token, userId, first = 20) {
      const { data } = await get(token, '/channels/followed', [
        ['user_id', userId],
        ['first', first],
      ]);
      return data.map((c) => ({ broadcasterId: c.broadcaster_id, broadcasterName: c.broadcaster_name }));
    },

    /** Latest videos (past broadcasts, highlights, uploads) of one channel. */
    async getVideos(token, broadcasterId, first = 5) {
      const { data } = await get(token, '/videos', [
        ['user_id', broadcasterId],
        ['first', first],
        ['sort', 'time'],
        ['type', 'all'],
      ]);
      return data;
    },

    /**
     * Newest clips of one channel since startedAt (ISO date). Twitch can only
     * sort clips by views, so take as many as it allows and sort them here.
     */
    async getClips(token, broadcasterId, startedAt, count = 5) {
      const { data } = await get(token, '/clips', [
        ['broadcaster_id', broadcasterId],
        ['started_at', startedAt],
        ['first', 100],
      ]);
      return data.toSorted((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at)).slice(0, count);
    },
  };
}
