// Saving fetched posts without duplicates, and reading a user's feed.
import { inTransaction } from './database.js';

const MAX_LIMIT = 500;

/**
 * Saves posts for a user. A post already stored (same platform + platform id)
 * is updated, never inserted twice. All or nothing: one bad post rolls back the batch.
 *
 * @param {import('node:sqlite').DatabaseSync} db
 * @param {number} userId
 * @param {import('../platforms/normalizedPost.js').NormalizedPost[]} posts
 * @returns {{ inserted: number, updated: number, added: number }}
 *   inserted/updated = rows in the database; added = posts new to this user's feed
 */
export function upsertPosts(db, userId, posts, now = new Date()) {
  const fetchedAt = now.toISOString();
  const findPost = db.prepare('SELECT id FROM posts WHERE platform = ? AND platform_post_id = ?');
  const insertPost = db.prepare(
    `INSERT INTO posts (platform, platform_post_id, kind, author_id, author_name, author_avatar_url,
                        title, text, post_url, created_at, first_fetched_at, last_fetched_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
  );
  const updatePost = db.prepare(
    `UPDATE posts SET kind = ?, author_id = ?, author_name = ?, author_avatar_url = ?,
                      title = ?, text = ?, post_url = ?, created_at = ?, last_fetched_at = ?
     WHERE id = ?`,
  );
  const deleteMedia = db.prepare('DELETE FROM media WHERE post_id = ?');
  const insertMedia = db.prepare(
    `INSERT INTO media (post_id, position, type, url, thumbnail_url, width, height)
     VALUES (?, ?, ?, ?, ?, ?, ?)`,
  );
  const linkUser = db.prepare('INSERT OR IGNORE INTO user_posts (user_id, post_id) VALUES (?, ?)');

  return inTransaction(db, () => {
    let inserted = 0;
    let updated = 0;
    let added = 0;
    for (const p of posts) {
      // One format for every stored date, so "created_at < before" compares correctly.
      const createdAt = new Date(p.createdAt).toISOString();
      const fields = [
        p.kind,
        p.authorId,
        p.authorName,
        p.authorAvatarUrl ?? null,
        p.title ?? null,
        p.text ?? null,
        p.postUrl ?? null,
        createdAt,
      ];
      const existing = findPost.get(p.platform, p.platformPostId);
      let postId;
      if (existing) {
        postId = existing.id;
        updatePost.run(...fields, fetchedAt, postId);
        deleteMedia.run(postId);
        updated++;
      } else {
        const res = insertPost.run(p.platform, p.platformPostId, ...fields, fetchedAt, fetchedAt);
        postId = Number(res.lastInsertRowid);
        inserted++;
      }
      (p.media ?? []).forEach((m, position) => {
        insertMedia.run(postId, position, m.type, m.url, m.thumbnailUrl ?? null, m.width ?? null, m.height ?? null);
      });
      added += Number(linkUser.run(userId, postId).changes); // 0 if it was already in their feed
    }
    return { inserted, updated, added };
  });
}

/**
 * The user's posts, newest first, with their media. Filters run in the app.
 * @param {{ before?: string, limit?: number }} options before = ISO date, for paging
 */
export function queryFeed(db, userId, { before, limit = 300 } = {}) {
  const n = Math.min(Math.max(1, limit), MAX_LIMIT);
  const rows = before
    ? db
        .prepare(
          `SELECT p.* FROM posts p JOIN user_posts up ON up.post_id = p.id
           WHERE up.user_id = ? AND p.created_at < ?
           ORDER BY p.created_at DESC, p.id DESC LIMIT ?`,
        )
        .all(userId, new Date(before).toISOString(), n)
    : db
        .prepare(
          `SELECT p.* FROM posts p JOIN user_posts up ON up.post_id = p.id
           WHERE up.user_id = ?
           ORDER BY p.created_at DESC, p.id DESC LIMIT ?`,
        )
        .all(userId, n);
  if (rows.length === 0) return [];

  const mediaByPost = new Map();
  const mediaRows = db
    .prepare(
      `SELECT * FROM media WHERE post_id IN (SELECT value FROM json_each(?))
       ORDER BY post_id, position`,
    )
    .all(JSON.stringify(rows.map((r) => r.id)));
  for (const m of mediaRows) {
    if (!mediaByPost.has(m.post_id)) mediaByPost.set(m.post_id, []);
    mediaByPost.get(m.post_id).push({
      type: m.type,
      url: m.url,
      thumbnailUrl: m.thumbnail_url,
      width: m.width,
      height: m.height,
    });
  }

  return rows.map((r) => ({
    id: r.id,
    platform: r.platform,
    platformPostId: r.platform_post_id,
    kind: r.kind,
    author: { id: r.author_id, name: r.author_name, avatarUrl: r.author_avatar_url },
    title: r.title,
    text: r.text,
    postUrl: r.post_url,
    createdAt: r.created_at,
    media: mediaByPost.get(r.id) ?? [],
  }));
}
