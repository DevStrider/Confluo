// Entry point: `npm start` (reads server/.env).
import { createApp } from './app.js';
import { loadConfig } from './config.js';
import { openDatabase } from './db/database.js';

let config;
try {
  config = loadConfig(process.env);
} catch (err) {
  console.error(err.message);
  process.exit(1);
}

const db = openDatabase(config.dbPath);

// The Twitch/Tumblr clients are wired in with the routes (Task 8).
const app = createApp({ config, db });

app.listen(config.port, () => {
  console.log(`Confluo server on http://localhost:${config.port}`);
});
