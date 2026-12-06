// OAuth2 settings for each platform. Client ids/secrets come from the config
// (server/.env), never from the code.

/**
 * @typedef {{ name: string, authorizeUrl: string, tokenUrl: string, scopes: string[],
 *   clientId: string, clientSecret: string }} Provider
 */

/** @returns {{ twitch: Provider, tumblr: Provider }} */
export function createProviders(config) {
  return {
    twitch: {
      name: 'twitch',
      authorizeUrl: 'https://id.twitch.tv/oauth2/authorize',
      tokenUrl: 'https://id.twitch.tv/oauth2/token',
      scopes: ['user:read:follows'], // needed to list the channels the user follows
      clientId: config.twitch.clientId,
      clientSecret: config.twitch.clientSecret,
    },
    tumblr: {
      name: 'tumblr',
      authorizeUrl: 'https://www.tumblr.com/oauth2/authorize',
      tokenUrl: 'https://api.tumblr.com/v2/oauth2/token',
      scopes: ['basic', 'offline_access'], // basic = read dashboard, offline_access = refresh token
      clientId: config.tumblr.clientId,
      clientSecret: config.tumblr.clientSecret,
    },
  };
}
