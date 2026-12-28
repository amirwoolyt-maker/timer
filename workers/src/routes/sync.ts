import { authenticateRequest } from '../authMiddleware';
import { errorResponse, jsonResponse, readJsonBody } from '../http';
import { Env } from '../types';

export const VALID_SYNC_ENTITY_TYPES = new Set([
  'tasks',
  'notes',
  'projects',
  'study_sessions',
  'alarms',
  'books',
  'habits',
  'custom_quests',
  'weekly_slots',
  'weekly_exceptions',
  'gamification',
  'task_configs',
  'project_metas',
  'note_metas',
]);

const MAX_SYNC_BATCH = 200;
const MAX_GET_LIMIT = 500;
const DEFAULT_GET_LIMIT = 500;
const MAX_FUTURE_SKEW_MS = 5 * 60 * 1000;
const MAX_PAYLOAD_JSON_BYTES = 32_768;

interface SyncItemRow {
  entity_type: string;
  entity_id: string;
  payload_json: string;
  updated_at: string;
  deleted_at: string | null;
}

interface IncomingSyncItem {
  entityType: string;
  entityId: string;
  payload: Record<string, unknown>;
  updatedAt: string;
  deletedAt: string | null;
}

function parseIsoTimestamp(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  const ms = Date.parse(trimmed);
  if (Number.isNaN(ms)) return null;
  return new Date(ms).toISOString();
}

function parsePayloadJson(raw: string): Record<string, unknown> {
  try {
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    // Ignore malformed payload
  }
  return {};
}

export async function handleGetSync(
  request: Request,
  env: Env,
): Promise<Response> {
  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }

  const url = new URL(request.url);
  const sinceParam = url.searchParams.get('since');
  const entityTypeParam = url.searchParams.get('entityType');
  const limitParam = url.searchParams.get('limit');
  const offsetParam = url.searchParams.get('offset') ?? url.searchParams.get('cursor');

  let limit = DEFAULT_GET_LIMIT;
  if (limitParam !== null && limitParam.trim() !== '') {
    const parsedLimit = Number.parseInt(limitParam, 10);
    if (!Number.isFinite(parsedLimit) || parsedLimit < 1) {
      return errorResponse(400, 'Invalid limit parameter', env);
    }
    limit = Math.min(MAX_GET_LIMIT, parsedLimit);
  }

  let offset = 0;
  if (offsetParam !== null && offsetParam.trim() !== '') {
    const parsedOffset = Number.parseInt(offsetParam, 10);
    if (!Number.isFinite(parsedOffset) || parsedOffset < 0 || !/^\d+$/.test(offsetParam.trim())) {
      return errorResponse(400, 'Invalid offset parameter', env);
    }
    offset = parsedOffset;
  }

  let sinceIso: string | null = null;
  if (sinceParam !== null && sinceParam.trim() !== '') {
    sinceIso = parseIsoTimestamp(sinceParam);
    if (!sinceIso) {
      return errorResponse(400, 'Invalid since timestamp', env);
    }
  }

  if (entityTypeParam !== null && entityTypeParam.trim() !== '') {
    if (!VALID_SYNC_ENTITY_TYPES.has(entityTypeParam.trim())) {
      return errorResponse(400, 'Unknown entityType', env);
    }
  }

  const conditions: string[] = ['user_id = ?'];
  const bindings: unknown[] = [auth.user.id];

  if (entityTypeParam && entityTypeParam.trim() !== '') {
    conditions.push('entity_type = ?');
    bindings.push(entityTypeParam.trim());
  }
  if (sinceIso) {
    conditions.push('updated_at > ?');
    bindings.push(sinceIso);
  }

  const sql = `SELECT entity_type, entity_id, payload_json, updated_at, deleted_at
     FROM user_sync_items
     WHERE ${conditions.join(' AND ')}
     ORDER BY updated_at ASC, entity_type ASC, entity_id ASC
     LIMIT ? OFFSET ?`;

  const result = await env.DB.prepare(sql)
    .bind(...bindings, limit + 1, offset)
    .all<SyncItemRow>();

  const rows = result.results ?? [];
  const hasMore = rows.length > limit;
  const pageRows = hasMore ? rows.slice(0, limit) : rows;
  const nextOffset = hasMore ? offset + pageRows.length : null;

  const items = pageRows.map((row) => ({
    entityType: row.entity_type,
    entityId: row.entity_id,
    payload: parsePayloadJson(row.payload_json),
    updatedAt: row.updated_at,
    deletedAt: row.deleted_at,
  }));

  return jsonResponse(
    {
      ok: true,
      items,
      hasMore,
      nextOffset,
      serverTime: new Date().toISOString(),
    },
    200,
    env,
  );
}

export async function handlePostSync(
  request: Request,
  env: Env,
): Promise<Response> {
  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }

  const bodyResult = await readJsonBody<{ items?: unknown }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const rawItems = bodyResult.data.items;
  if (!Array.isArray(rawItems)) {
    return errorResponse(400, 'items must be an array', env);
  }
  if (rawItems.length > MAX_SYNC_BATCH) {
    return errorResponse(400, `items exceeds max batch size (${MAX_SYNC_BATCH})`, env);
  }

  const serverNowMs = Date.now();
  const serverNowIso = new Date(serverNowMs).toISOString();
  const maxAllowedMs = serverNowMs + MAX_FUTURE_SKEW_MS;

  const utf8Encoder = new TextEncoder();
  const validated: IncomingSyncItem[] = [];
  for (let i = 0; i < rawItems.length; i++) {
    const raw = rawItems[i];
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
      return errorResponse(400, `Invalid sync item at index ${i}`, env);
    }
    const obj = raw as Record<string, unknown>;
    const entityType = typeof obj.entityType === 'string' ? obj.entityType.trim() : '';
    if (!VALID_SYNC_ENTITY_TYPES.has(entityType)) {
      return errorResponse(400, `Unknown entityType at index ${i}`, env);
    }

    const entityId = typeof obj.entityId === 'string' ? obj.entityId.trim() : '';
    if (!entityId || entityId.length > 128) {
      return errorResponse(400, `Invalid entityId at index ${i}`, env);
    }

    let updatedAt = parseIsoTimestamp(obj.updatedAt);
    if (!updatedAt) {
      return errorResponse(400, `Invalid updatedAt at index ${i}`, env);
    }
    // Clamp absurd future timestamps so a skewed client clock cannot poison LWW.
    if (Date.parse(updatedAt) > maxAllowedMs) {
      updatedAt = serverNowIso;
    }

    let deletedAt: string | null = null;
    if (obj.deletedAt !== undefined && obj.deletedAt !== null && obj.deletedAt !== '') {
      deletedAt = parseIsoTimestamp(obj.deletedAt);
      if (!deletedAt) {
        return errorResponse(400, `Invalid deletedAt at index ${i}`, env);
      }
      if (Date.parse(deletedAt) > maxAllowedMs) {
        deletedAt = serverNowIso;
      }
    }

    const payload = obj.payload;
    if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
      return errorResponse(400, `payload must be an object at index ${i}`, env);
    }
    const payloadJson = JSON.stringify(payload);
    if (utf8Encoder.encode(payloadJson).byteLength > MAX_PAYLOAD_JSON_BYTES) {
      return errorResponse(400, `payload too large at index ${i}`, env);
    }

    validated.push({
      entityType,
      entityId,
      payload: payload as Record<string, unknown>,
      updatedAt,
      deletedAt,
    });
  }

  if (validated.length > 0) {
    const upsertSql = `INSERT INTO user_sync_items (user_id, entity_type, entity_id, payload_json, updated_at, deleted_at)
       VALUES (?, ?, ?, ?, ?, ?)
       ON CONFLICT(user_id, entity_type, entity_id) DO UPDATE SET
         payload_json = CASE
           WHEN excluded.updated_at >= user_sync_items.updated_at THEN excluded.payload_json
           ELSE user_sync_items.payload_json
         END,
         deleted_at = CASE
           WHEN excluded.updated_at >= user_sync_items.updated_at THEN excluded.deleted_at
           ELSE user_sync_items.deleted_at
         END,
         updated_at = CASE
           WHEN excluded.updated_at >= user_sync_items.updated_at THEN excluded.updated_at
           ELSE user_sync_items.updated_at
         END`;

    const statements = validated.map((item) =>
      env.DB.prepare(upsertSql).bind(
        auth.user.id,
        item.entityType,
        item.entityId,
        JSON.stringify(item.payload),
        item.updatedAt,
        item.deletedAt,
      ),
    );
    await env.DB.batch(statements);
  }

  return jsonResponse(
    {
      ok: true,
      accepted: validated.length,
      serverTime: new Date().toISOString(),
    },
    200,
    env,
  );
}
