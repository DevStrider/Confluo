// Random secrets and hashing used by pairing, sessions, OAuth state and PKCE.
import { randomBytes, randomInt, createHash } from 'node:crypto';

/** URL-safe random string; 32 bytes → 43 characters, 256 bits of entropy. */
export function randomToken(bytes = 32) {
  return randomBytes(bytes).toString('base64url');
}

/** Hex SHA-256. Only hashes of pairing codes, session tokens and handoff codes are stored. */
export function sha256(value) {
  return createHash('sha256').update(value).digest('hex');
}

/** PKCE (RFC 7636) S256: challenge = base64url(sha256(verifier)). */
export function pkcePair() {
  const verifier = randomToken(48); // 64 chars, within the 43–128 allowed
  const challenge = createHash('sha256').update(verifier).digest('base64url');
  return { verifier, challenge };
}

// Crockford base32: no I, L, O, U, so codes are easy to read aloud and type.
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/** 8-character one-time pairing code shown as XXXX-XXXX (40 bits). */
export function newPairingCode() {
  let code = '';
  for (let i = 0; i < 8; i += 1) code += CROCKFORD[randomInt(CROCKFORD.length)];
  return `${code.slice(0, 4)}-${code.slice(4)}`;
}

/** What the user typed → canonical code: uppercase, no separators, look-alikes mapped. */
export function normalizePairingCode(input) {
  return String(input ?? '')
    .toUpperCase()
    .replace(/[\s-]/g, '')
    .replace(/O/g, '0')
    .replace(/[IL]/g, '1');
}
