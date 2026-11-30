// Test harness for the platform connection flow: a real app + in-memory DB
// with the OAuth modules replaced by controllable stubs.
import { createApp } from '../../src/index.js';
import { openDb } from '../../src/db/db.js';
import { createPairingCode, redeemPairingCode } from '../../src/security/pairing.js';
import { UpstreamError } from '../../src/platforms/errors.js';
import { startTestServer, fakeClock, captureLogger } from '../helpers.js';

export const CONFIG = {
  igAppId: 'ig-app', igAppSecret: 'ig-secret', mastodonInstance: 'https://mastodon.example.invalid',
  publicUrl: 'https://confluo.example.invalid', port: 0, dbPath: ':memory:', logLevel: 'debug',
};

export function stubOauth() {
  const calls = { registerApp: 0, revokeToken: [], exchange: [] };
  const profiles = { instagram: { platformUserId: 'ig-1', handle: 'confluo_demo', displayName: 'Confluo', avatarUrl: null },
    mastodon: { platformUserId: 'm-1', handle: '@confluo@mastodon.example.invalid', displayName: 'Confluo Team', avatarUrl: null } };
  const failures = {};
  const oauth = {
    instagram: {
      authorizeUrl: ({ appId, redirectUri, state }) => `https://www.instagram.com/oauth/authorize?client_id=${appId}&redirect_uri=${encodeURIComponent(redirectUri)}&state=${state}`,
      cleanCode: (c) => String(c).replace(/#_$/, ''),
      exchangeCode: async ({ code }) => {
        calls.exchange.push({ platform: 'instagram', code });
        if (failures.instagram) throw new UpstreamError('auth_expired', `exchange failed for code=${code} access_token=LEAKME`);
        return { shortToken: 'short-ig-token', userId: profiles.instagram.platformUserId };
      },
      exchangeLongLived: async ({ now }) => ({ accessToken: 'IG-LONG-LIVED-TOKEN', expiresAt: new Date(now.getTime() + 60 * 24 * 3600_000) }),
      fetchProfile: async () => ({ ...profiles.instagram }),
    },
    mastodon: {
      registerApp: async () => { calls.registerApp += 1; return { clientId: 'm-client', clientSecret: 'm-secret' }; },
      authorizeUrl: ({ state, codeChallenge }) => `https://mastodon.example.invalid/oauth/authorize?state=${state}&code_challenge=${codeChallenge}`,
      exchangeCode: async ({ code, codeVerifier }) => {
        calls.exchange.push({ platform: 'mastodon', code, codeVerifier });
        if (failures.mastodon) throw new UpstreamError('network', 'boom');
        return { accessToken: 'MASTODON-TOKEN', scope: 'read:statuses profile' };
      },
      fetchProfile: async () => ({ ...profiles.mastodon }),
      revokeToken: async (args) => { calls.revokeToken.push(args); },
    },
  };
  return { oauth, calls, profiles, failures };
}

export async function connectHarness() {
  const db = openDb(':memory:');
  const clock = fakeClock('2026-12-01T10:00:00.000Z');
  const { logger, text } = captureLogger();
  const stubs = stubOauth();
  const server = await startTestServer(createApp({ db, clock, logger, config: CONFIG, oauth: stubs.oauth }));
  const newSession = () => redeemPairingCode(db, { code: createPairingCode(db, clock.now()), deviceName: 'Phone', now: clock.now() }).sessionToken;
  const call = (method, path, { token, body } = {}) => fetch(`${server.baseUrl}${path}`, {
    method, redirect: 'manual',
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  /** Runs start → (fake platform redirect) → callback; returns the callback's Location. */
  const login = async (platform, token, { code = 'auth-code-123', tamper } = {}) => {
    const start = await call('POST', `/api/connect/${platform}/start`, { token });
    const { authorize_url: authorizeUrl } = await start.json();
    let state = new URL(authorizeUrl).searchParams.get('state');
    if (tamper) state = tamper(state);
    const cb = await call('GET', `/oauth/${platform}/callback?code=${encodeURIComponent(code)}&state=${encodeURIComponent(state)}`);
    return { location: cb.headers.get('location'), status: cb.status, state };
  };
  const handoffFrom = (location) => new URL(location).searchParams.get('handoff');
  return {
    db, clock, logs: text, stubs, call, login, newSession, handoffFrom,
    close: async () => { await server.close(); db.close(); },
  };
}
