// Twitch behind the same interface as the Tumblr source:
//   getProfile(token)              → who logged in
//   fetchLatestPosts(token, acc)   → latest VODs + clips of the channels they follow
import { createTwitchClient } from './twitchClient.js';
import { mapClip, mapVideo } from './twitchMapper.js';

const FOLLOWED_CHANNELS = 20;
const VIDEOS_PER_CHANNEL = 5;
const CLIPS_PER_CHANNEL = 5;
const CLIP_WINDOW_MS = 7 * 24 * 60 * 60 * 1000; // clips from the last 7 days

export function createTwitchSource({ clientId, fetchFn, now = () => new Date() }) {
  const client = createTwitchClient({ clientId, fetchFn });

  return {
    platform: 'twitch',

    async getProfile(token) {
      const me = await client.getMe(token);
      return { platformUserId: me.id, username: me.login };
    },

    async fetchLatestPosts(token, account) {
      const channels = await client.getFollowedChannels(token, account.platformUserId, FOLLOWED_CHANNELS);
      if (channels.length === 0) return [];

      const since = new Date(now().getTime() - CLIP_WINDOW_MS).toISOString();
      // Every channel's videos and clips in parallel; one failing doesn't stop the rest.
      const results = await Promise.allSettled(
        channels.flatMap((c) => [
          client.getVideos(token, c.broadcasterId, VIDEOS_PER_CHANNEL).then((list) => ({ kind: 'videos', list })),
          client
            .getClips(token, c.broadcasterId, since, CLIPS_PER_CHANNEL)
            .then((list) => ({ kind: 'clips', list })),
        ]),
      );
      const ok = results.filter((r) => r.status === 'fulfilled').map((r) => r.value);
      if (ok.length === 0) throw results[0].reason; // nothing worked: let the refresh report it

      const videos = ok.filter((r) => r.kind === 'videos').flatMap((r) => r.list);
      const clips = ok.filter((r) => r.kind === 'clips').flatMap((r) => r.list);

      // Avatars are nice to have: if they fail, the app shows initials instead.
      let avatars = new Map();
      try {
        avatars = await client.getUsers(
          token,
          channels.map((c) => c.broadcasterId),
        );
      } catch {
        avatars = new Map();
      }
      const avatarOf = (id) => avatars.get(id)?.profileImageUrl ?? null;

      return [
        ...videos.map((v) => mapVideo(v, avatarOf(v.user_id))),
        ...clips.map((c) => mapClip(c, avatarOf(c.broadcaster_id))),
      ];
    },
  };
}
