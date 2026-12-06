// The platforms Confluo supports, with the names shown to users.
export const LABELS = { twitch: 'Twitch', tumblr: 'Tumblr' };

/** True only for 'twitch' and 'tumblr' (also safe for input like "constructor"). */
export const isPlatform = (name) => Object.hasOwn(LABELS, name);
