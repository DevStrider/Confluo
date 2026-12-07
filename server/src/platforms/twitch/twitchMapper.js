// Turns Twitch Helix JSON into the shared NormalizedPost shape.
// Twitch has no "posts", so a post is a past broadcast (VOD) or a clip.

/** @returns {import('../normalizedPost.js').NormalizedPost} */
export function mapVideo(video, avatarUrl) {
  // While a stream is live, its recording has no thumbnail yet (empty, or a
  // "processing" picture that doesn't load), so show the live preview.
  const hasThumbnail = video.thumbnail_url && !video.thumbnail_url.includes('/404_processing');
  const thumbnail = hasThumbnail
    ? video.thumbnail_url.replace('%{width}', '640').replace('%{height}', '360')
    : `https://static-cdn.jtvnw.net/previews-ttv/live_user_${video.user_login}-640x360.jpg`;
  return {
    platform: 'twitch',
    platformPostId: `vod:${video.id}`,
    kind: 'vod',
    authorId: video.user_id,
    authorName: video.user_name,
    authorAvatarUrl: avatarUrl ?? null,
    title: video.title,
    text: video.description || null,
    postUrl: video.url,
    createdAt: new Date(video.created_at).toISOString(),
    media: [
      {
        type: 'embed',
        url: `https://player.twitch.tv/?video=v${video.id}`,
        thumbnailUrl: thumbnail,
        width: 640,
        height: 360,
      },
    ],
  };
}

/** @returns {import('../normalizedPost.js').NormalizedPost} */
export function mapClip(clip, avatarUrl) {
  return {
    platform: 'twitch',
    platformPostId: `clip:${clip.id}`,
    kind: 'clip',
    authorId: clip.broadcaster_id,
    authorName: clip.broadcaster_name,
    authorAvatarUrl: avatarUrl ?? null,
    title: clip.title,
    text: `Clipped by ${clip.creator_name}`,
    postUrl: clip.url,
    createdAt: new Date(clip.created_at).toISOString(),
    media: [{ type: 'embed', url: clip.embed_url, thumbnailUrl: clip.thumbnail_url, width: 480, height: 272 }],
  };
}
