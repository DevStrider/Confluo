// The one post shape every platform is mapped into before it is saved.
// Twitch and Tumblr mappers (Tasks 4 and 6) produce it; postsRepo stores it.

/**
 * @typedef {Object} NormalizedMedia
 * @property {'image'|'video'|'embed'} type  embed = a player URL (Twitch) or an external video link
 * @property {string} url
 * @property {string|null} thumbnailUrl
 * @property {number|null} width
 * @property {number|null} height
 */

/**
 * @typedef {Object} NormalizedPost
 * @property {'twitch'|'tumblr'} platform
 * @property {string} platformPostId   the platform's own id (Twitch: "vod:<id>" / "clip:<id>")
 * @property {'text'|'photo'|'video'|'vod'|'clip'} kind
 * @property {string} authorId
 * @property {string} authorName
 * @property {string|null} authorAvatarUrl
 * @property {string|null} title
 * @property {string|null} text
 * @property {string} postUrl          link to the post on the platform
 * @property {string} createdAt        ISO-8601
 * @property {NormalizedMedia[]} media
 */

export {};
