import { authenticateRequest } from '../authMiddleware';
import { constantTimeEqual } from '../crypto';
import { errorResponse, jsonResponse, readJsonBody } from '../http';
import { maskProfanity } from '../profanity';
import { EntryRow, Env, PublicEntry } from '../types';
import {
  resolveEntryId,
  VALID_COLLECTIONS,
  validateEntryPayloadSync,
  ValidationError,
} from '../validation';

const RESTRICTED_LIST_COLLECTIONS = new Set(['reports', 'audit_logs']);

const ALLOWED_META_KEYS: Record<string, ReadonlySet<string>> = {
  posts: new Set(['tag', 'category', 'mood']),
  comments: new Set(['replyTo']),
  likes: new Set([]),
  rooms: new Set(['subject', 'grade', 'capacity', 'isPrivate', 'topic']),
  members: new Set(['role', 'status']),
  messages: new Set(['replyTo', 'kind']),
  scores: new Set(['boardId', 'avatar', 'grade', 'track']),
  reports: new Set(['targetId', 'targetCollection', 'reason', 'status']),
  audit_logs: new Set(['action', 'targetId', 'targetCollection', 'reason']),
};

function isAdminSecret(request: Request, env: Env): boolean {
  const adminSecretHeader = request.headers.get('x-admin-secret') ?? '';
  return (
    Boolean(env.ADMIN_SECRET) &&
    adminSecretHeader.length > 0 &&
    constantTimeEqual(adminSecretHeader, env.ADMIN_SECRET!)
  );
}

function sanitizeExtraMeta(
  collection: string,
  extraMeta: Record<string, unknown>,
): Record<string, unknown> {
  const allowed = ALLOWED_META_KEYS[collection];
  if (!allowed || allowed.size === 0) return {};
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(extraMeta)) {
    if (!allowed.has(key)) continue;
    if (typeof value === 'string') {
      out[key] = maskProfanity(value.slice(0, 300));
    } else if (
      typeof value === 'number' ||
      typeof value === 'boolean' ||
      value === null
    ) {
      out[key] = value;
    }
  }
  return out;
}

function toPublicEntry(row: EntryRow): PublicEntry {
  let meta: Record<string, unknown> = {};
  try {
    const parsed = JSON.parse(row.meta_json);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      meta = parsed as Record<string, unknown>;
    }
  } catch {
    meta = {};
  }

  return {
    id: row.id,
    collection: row.collection,
    ownerId: row.owner_id,
    name: String(meta.name ?? 'همراه راهیار'),
    title: row.title,
    body: row.body,
    parentId: String(meta.parentId ?? ''),
    meta,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export async function handleListEntries(
  request: Request,
  env: Env,
  collection: string,
): Promise<Response> {
  if (!VALID_COLLECTIONS.has(collection)) {
    return errorResponse(400, 'Unknown collection', env);
  }

  const isRestricted = RESTRICTED_LIST_COLLECTIONS.has(collection);
  const hasAdminSecret = isAdminSecret(request, env);
  const auth = await authenticateRequest(request, env);
  if (!auth && !(isRestricted && hasAdminSecret)) {
    return errorResponse(401, 'Authentication required', env);
  }
  if (isRestricted && !hasAdminSecret && auth!.user.role !== 'admin') {
    return errorResponse(403, 'Admin privileges required', env);
  }

  const url = new URL(request.url);
  const parentId = url.searchParams.get('parentId');
  const limitParam = Number.parseInt(url.searchParams.get('limit') ?? '50', 10);
  const limit = Number.isFinite(limitParam)
    ? Math.max(1, Math.min(100, limitParam))
    : 50;

  // Query recent entries in collection; filter by parentId if provided
  const result = parentId
    ? await env.DB.prepare(
        `SELECT id, collection, owner_id, title, body, meta_json, created_at, updated_at
         FROM entries
         WHERE collection = ? AND json_extract(meta_json, '$.parentId') = ?
         ORDER BY created_at DESC
         LIMIT ?`,
      )
        .bind(collection, parentId, limit)
        .all<EntryRow>()
    : await env.DB.prepare(
        `SELECT id, collection, owner_id, title, body, meta_json, created_at, updated_at
         FROM entries
         WHERE collection = ?
         ORDER BY created_at DESC
         LIMIT ?`,
      )
        .bind(collection, limit)
        .all<EntryRow>();

  const entries = (result.results ?? []).map(toPublicEntry);
  return jsonResponse({ ok: true, entries }, 200, env);
}

export async function handleCreateEntry(
  request: Request,
  env: Env,
  collection: string,
): Promise<Response> {
  if (!VALID_COLLECTIONS.has(collection)) {
    return errorResponse(400, 'Unknown collection', env);
  }

  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }

  const bodyResult = await readJsonBody<{
    id?: unknown;
    title?: unknown;
    body?: unknown;
    parentId?: unknown;
    meta?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const rawBodyVal = bodyResult.data.body;
  let rawBody: string;
  if (rawBodyVal === undefined || rawBodyVal === null) {
    rawBody = '';
  } else if (typeof rawBodyVal === 'string') {
    rawBody = rawBodyVal;
  } else if (collection === 'scores' && typeof rawBodyVal === 'number') {
    rawBody = String(rawBodyVal);
  } else {
    return errorResponse(400, 'body must be a string', env);
  }

  const rawParentVal = bodyResult.data.parentId;
  if (rawParentVal !== undefined && rawParentVal !== null && typeof rawParentVal !== 'string') {
    return errorResponse(400, 'parentId must be a string', env);
  }
  const rawParentId = rawParentVal ?? '';

  const rawTitleVal = bodyResult.data.title;
  if (rawTitleVal !== undefined && rawTitleVal !== null && typeof rawTitleVal !== 'string') {
    return errorResponse(400, 'title must be a string', env);
  }
  const rawTitle = rawTitleVal ?? '';

  const requestedId =
    typeof bodyResult.data.id === 'string' ? bodyResult.data.id : undefined;

  if (
    bodyResult.data.meta !== undefined &&
    (typeof bodyResult.data.meta !== 'object' ||
      bodyResult.data.meta === null ||
      Array.isArray(bodyResult.data.meta))
  ) {
    return errorResponse(400, 'meta must be an object', env);
  }
  const extraMeta = (bodyResult.data.meta as Record<string, unknown> | undefined) ?? {};
  if (JSON.stringify(extraMeta).length > 2048) {
    return errorResponse(400, 'meta exceeds maximum size', env);
  }

  let validated: { body: string; parentId: string; title: string };
  let entryId: string;
  try {
    validated = validateEntryPayloadSync({
      collection,
      ownerId: auth.user.id,
      body: rawBody,
      parentId: rawParentId,
      title: rawTitle,
    });
    entryId = await resolveEntryId({
      collection,
      ownerId: auth.user.id,
      parentId: validated.parentId,
      body: validated.body,
      requestedId,
    });
  } catch (err) {
    if (err instanceof ValidationError) {
      return errorResponse(400, err.message, env);
    }
    throw err;
  }

  // Check global ID uniqueness across collections, and verify ownership (or admin)
  const existing = await env.DB.prepare(
    'SELECT id, collection, owner_id, created_at FROM entries WHERE id = ? LIMIT 1',
  )
    .bind(entryId)
    .first<{ id: string; collection: string; owner_id: string; created_at: string }>();

  if (existing) {
    if (existing.collection !== collection) {
      return errorResponse(409, 'Entry ID already exists in another collection', env);
    }
    if (existing.owner_id !== auth.user.id && auth.user.role !== 'admin') {
      return errorResponse(403, 'Forbidden', env);
    }
  }

  const maskedName = maskProfanity(auth.user.name) || 'همراه راهیار';
  const safeExtraMeta = sanitizeExtraMeta(collection, extraMeta);

  const metaObj: Record<string, unknown> = {
    ...safeExtraMeta,
    name: maskedName,
    parentId: validated.parentId,
  };
  const metaJson = JSON.stringify(metaObj);
  const nowIso = new Date().toISOString();
  const createdAt = existing?.created_at ?? nowIso;

  await env.DB.prepare(
    `INSERT INTO entries (id, collection, owner_id, title, body, meta_json, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(id) DO UPDATE SET
       title = excluded.title,
       body = excluded.body,
       meta_json = excluded.meta_json,
       updated_at = excluded.updated_at`,
  )
    .bind(
      entryId,
      collection,
      auth.user.id,
      validated.title,
      validated.body,
      metaJson,
      createdAt,
      nowIso,
    )
    .run();

  const entry = toPublicEntry({
    id: entryId,
    collection,
    owner_id: auth.user.id,
    title: validated.title,
    body: validated.body,
    meta_json: metaJson,
    created_at: createdAt,
    updated_at: nowIso,
  });

  return jsonResponse({ ok: true, id: entryId, entry }, existing ? 200 : 201, env);
}

export async function handleDeleteEntry(
  request: Request,
  env: Env,
  collection: string,
  entryId: string,
): Promise<Response> {
  if (!VALID_COLLECTIONS.has(collection)) {
    return errorResponse(400, 'Unknown collection', env);
  }

  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }

  const existing = await env.DB.prepare(
    'SELECT id, owner_id FROM entries WHERE id = ? AND collection = ? LIMIT 1',
  )
    .bind(entryId, collection)
    .first<{ id: string; owner_id: string }>();

  if (!existing) {
    return errorResponse(404, 'Entry not found', env);
  }

  if (existing.owner_id !== auth.user.id && auth.user.role !== 'admin') {
    return errorResponse(403, 'Forbidden', env);
  }

  await env.DB.prepare('DELETE FROM entries WHERE id = ? AND collection = ?')
    .bind(entryId, collection)
    .run();

  return jsonResponse({ ok: true }, 200, env);
}
