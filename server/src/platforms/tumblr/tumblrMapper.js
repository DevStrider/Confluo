// Turns a Tumblr NPF post into the shared NormalizedPost shape.
// NPF = "Neue Post Format": a post is a list of content blocks (text, image,
// video, link, ...). A reblog keeps the original post's blocks in `trail`.

function mediaFromBlock(block) {
  if (block.type === 'image' && block.media?.[0]?.url) {
    const best = block.media[0]; // Tumblr lists the largest size first
    return { type: 'image', url: best.url, thumbnailUrl: null, width: best.width ?? null, height: best.height ?? null };
  }
  if (block.type === 'video') {
    const poster = block.poster?.[0]?.url ?? null;
    if (block.media?.url) {
      // Hosted by Tumblr: a direct MP4 the app can play itself.
      return { type: 'video', url: block.media.url, thumbnailUrl: poster, width: block.media.width ?? null, height: block.media.height ?? null };
    }
    if (block.url) {
      // External (YouTube, Vimeo, ...): the app opens it instead of playing it.
      return { type: 'embed', url: block.url, thumbnailUrl: poster, width: null, height: null };
    }
  }
  return null;
}

// Link, audio and poll blocks carry no media the app can show, so they become
// text. Used only when the post has no text of its own.
function textFromBlock(block) {
  const lines = (...parts) => parts.filter((x) => typeof x === 'string' && x.trim()).join('\n') || null;
  switch (block.type) {
    case 'link':
      return lines(block.title, block.description, block.url);
    case 'audio':
      return block.title ? `♪ ${block.title}${block.artist ? ` by ${block.artist}` : ''}` : lines(block.url);
    case 'poll':
      return block.question
        ? lines(`Poll: ${block.question}`, ...(block.answers ?? []).map((a) => a.answer_text && `• ${a.answer_text}`))
        : null;
    default:
      return null;
  }
}

/**
 * @returns {import('../normalizedPost.js').NormalizedPost}
 * @throws {Error} when the post lacks its id, blog, link or timestamp
 */
export function mapTumblrPost(post) {
  if (!post?.id_string || !post.blog_name || !post.post_url || typeof post.timestamp !== 'number') {
    throw new Error(`Unusable Tumblr post ${post?.id_string ?? '(no id)'}`);
  }

  // Original (trail) blocks first, then whatever the reblogger added.
  const blocks = [...(post.trail ?? []).flatMap((t) => t.content ?? []), ...(post.content ?? [])];

  const ownTexts = blocks.filter((b) => b.type === 'text' && b.text?.trim()).map((b) => b.text);
  const texts = ownTexts.length > 0 ? ownTexts : blocks.map(textFromBlock).filter(Boolean);
  const media = blocks.map(mediaFromBlock).filter(Boolean);
  const kind = media.some((m) => m.type !== 'image') ? 'video' : media.length > 0 ? 'photo' : 'text';

  return {
    platform: 'tumblr',
    platformPostId: post.id_string,
    kind,
    authorId: post.blog?.uuid ?? post.blog_name,
    authorName: post.blog_name,
    authorAvatarUrl: `https://api.tumblr.com/v2/blog/${post.blog_name}/avatar/64`,
    title: null,
    text: texts.length > 0 ? texts.join('\n\n') : null,
    postUrl: post.post_url,
    createdAt: new Date(post.timestamp * 1000).toISOString(),
    media,
  };
}
