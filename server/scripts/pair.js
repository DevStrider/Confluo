// npm run pair -- [--device "Ali's iPhone"]
// Prints a one-time pairing code (valid 10 minutes) to type into the Confluo app.
import { openDb } from '../src/db/db.js';
import { createPairingCode, PAIRING_CODE_TTL_MS } from '../src/security/pairing.js';
import { dbPathFromEnv } from './db-path.js';

const deviceArg = process.argv.indexOf('--device');
const device = deviceArg > -1 ? process.argv[deviceArg + 1] : null;
const db = openDb(dbPathFromEnv());
const code = createPairingCode(db, new Date());
db.close();
console.log(`Pairing code${device ? ` for ${device}` : ''}: ${code}`);
console.log(`Valid for ${PAIRING_CODE_TTL_MS / 60_000} minutes, single use. Enter it in the Confluo app.`);
