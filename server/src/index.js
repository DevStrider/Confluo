// Entry point: `npm start` (reads server/.env).
import { createApp } from './app.js';
import { loadConfig } from './config.js';

let config;
try {
  config = loadConfig(process.env);
} catch (err) {
  console.error(err.message);
  process.exit(1);
}

// The database (Task 2) and the Twitch/Tumblr clients (Task 8) are wired in later.
const app = createApp({ config });

app.listen(config.port, () => {
  console.log(`Confluo server on http://localhost:${config.port}`);
});
