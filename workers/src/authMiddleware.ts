import { sha256Hex } from './crypto';
import { Env, PublicUser, UserProfile, UserRow } from './types';

export function parseProfileJson(raw: string): UserProfile {
  try {
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      const profile = { ...(parsed as UserProfile) };
      // Never expose legacy device-local photoPath stored in D1 profile_json.
      delete profile.photoPath;
      return profile;
    }
  } catch {
    // Ignore malformed profile JSON
  }
  return {};
}

export function toPublicUser(row: UserRow): PublicUser {
  return {
    id: row.id,
    email: row.email,
    name: row.name,
    role: row.role,
    profile: parseProfileJson(row.profile_json),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function extractBearerToken(request: Request): string | null {
  const auth = request.headers.get('Authorization');
  if (!auth) return null;
  const match = /^Bearer\s+(.+)$/i.exec(auth.trim());
  if (!match) return null;
  const token = match[1].trim();
  return token.length > 0 ? token : null;
}

export async function authenticateRequest(
  request: Request,
  env: Env,
): Promise<{ user: UserRow; tokenHash: string } | null> {
  const token = extractBearerToken(request);
  if (!token) return null;

  const tokenHash = await sha256Hex(token);
  const nowSec = Math.floor(Date.now() / 1000);

  const session = await env.DB.prepare(
    'SELECT user_id, expires_at FROM sessions WHERE token_hash = ? LIMIT 1',
  )
    .bind(tokenHash)
    .first<{ user_id: string; expires_at: number }>();

  if (!session || session.expires_at <= nowSec) {
    if (session) {
      await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?')
        .bind(tokenHash)
        .run();
    }
    return null;
  }

  const user = await env.DB.prepare(
    'SELECT id, email, name, role, profile_json, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
  )
    .bind(session.user_id)
    .first<UserRow>();

  if (!user) return null;
  return { user, tokenHash };
}
