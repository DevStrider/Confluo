// Entry point: `npm start` (reads server/.env).
import { createApp } from './app.js';
import { createProviders } from './auth/providers.js';
import { createStateStore } from './auth/stateStore.js';
import { loadConfig } from './config.js';
import { openDatabase } from './db/database.js';
import { createTumblrSource } from './platforms/tumblr/tumblrSource.js';
import { createTwitchSource } from './platforms/twitch/twitchSource.js';

let config;
try {
  config = loadConfig(process.env, process.argv);
} catch (err) {
  console.error(err.message);
  process.exit(1);
}

const app = createApp({
  config,
  db: openDatabase(config.dbPath),
  fetchFn: fetch,
  providers: createProviders(config),
  stateStore: createStateStore(),
  sources: {
    twitch: createTwitchSource({ clientId: config.twitch.clientId, fetchFn: fetch }),
    tumblr: createTumblrSource({ fetchFn: fetch }),
  },
});

app.listen(config.port, config.host, (err) => {
  if (err) {
    const inUse = err.code === 'EADDRINUSE';
    console.error(inUse ? `Port ${config.port} is already in use. Is the server already running?` : err.message);
    process.exit(1);
  }
  console.log(`Confluo server on http://localhost:${config.port}`);
  if (!config.host) console.log('Phone mode: every device on this Wi-Fi can connect. Use it on a network you trust.');
});
