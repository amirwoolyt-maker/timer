const encoder = new TextEncoder();

// uuid.NAMESPACE_OID = 6ba7b812-9dad-11d1-80b4-00c04fd430c8
const NAMESPACE_OID_BYTES = new Uint8Array([
  0x6b, 0xa7, 0xb8, 0x12, 0x9d, 0xad, 0x11, 0xd1,
  0x80, 0xb4, 0x00, 0xc0, 0x4f, 0xd4, 0x30, 0xc8,
]);

export async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode(input));
  return bytesToHex(new Uint8Array(digest));
}

export function bytesToHex(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    out += bytes[i].toString(16).padStart(2, '0');
  }
  return out;
}

/**
 * Constant-time string comparison for fixed-length secrets/hashes.
 * Avoids early return on character mismatch to prevent timing side-channels.
 */
export function constantTimeEqual(a: string, b: string): boolean {
  const aBytes = encoder.encode(a);
  const bBytes = encoder.encode(b);
  const maxLen = Math.max(aBytes.length, bBytes.length);
  let diff = aBytes.length ^ bBytes.length;
  for (let i = 0; i < maxLen; i++) {
    const x = i < aBytes.length ? aBytes[i] : 0;
    const y = i < bBytes.length ? bBytes[i] : 0;
    diff |= x ^ y;
  }
  return diff === 0;
}

/**
 * Generates a cryptographically secure 6-digit OTP using rejection sampling
 * to eliminate modulo bias.
 */
export function generateOtpCode(): string {
  const buf = new Uint32Array(1);
  const limit = Math.floor(0x100000000 / 1_000_000) * 1_000_000;
  let val = 0;
  do {
    crypto.getRandomValues(buf);
    val = buf[0];
  } while (val >= limit);
  return String(val % 1_000_000).padStart(6, '0');
}

/**
 * Generates a 256-bit URL-safe bearer session token.
 */
export function generateSessionToken(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

/**
 * Deterministic UUIDv5 matching Python's `uuid.uuid5(uuid.NAMESPACE_OID, f"{owner_id}:{parent_id}")`.
 */
export async function deterministicPairId(
  ownerId: string,
  parentId: string,
): Promise<string> {
  const nameBytes = encoder.encode(`${ownerId}:${parentId}`);
  const payload = new Uint8Array(NAMESPACE_OID_BYTES.length + nameBytes.length);
  payload.set(NAMESPACE_OID_BYTES, 0);
  payload.set(nameBytes, NAMESPACE_OID_BYTES.length);

  const hash = new Uint8Array(await crypto.subtle.digest('SHA-1', payload));
  // Set version 5 (0101) and RFC 4122 variant (10xx)
  hash[6] = (hash[6] & 0x0f) | 0x50;
  hash[8] = (hash[8] & 0x3f) | 0x80;

  const hex = bytesToHex(hash.subarray(0, 16));
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
}

const PBKDF2_ITERATIONS = 100_000;

export function generateSaltHex(byteLength = 16): string {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  return bytesToHex(bytes);
}

/**
 * Hashes a password using Web Crypto PBKDF2-SHA256 with a per-user random salt.
 */
export async function hashPassword(password: string, saltHex: string): Promise<string> {
  const keyMaterial = await crypto.subtle.importKey(
    'raw',
    encoder.encode(password),
    'PBKDF2',
    false,
    ['deriveBits'],
  );
  const derived = await crypto.subtle.deriveBits(
    {
      name: 'PBKDF2',
      salt: encoder.encode(saltHex),
      iterations: PBKDF2_ITERATIONS,
      hash: 'SHA-256',
    },
    keyMaterial,
    256,
  );
  return bytesToHex(new Uint8Array(derived));
}

export async function verifyPassword(
  password: string,
  saltHex: string,
  expectedHash: string,
): Promise<boolean> {
  if (!saltHex || !expectedHash) return false;
  const computed = await hashPassword(password, saltHex);
  return constantTimeEqual(computed, expectedHash);
}
