import { Env } from './types';

export function corsHeaders(env: Env): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': env.CORS_ORIGIN || '*',
    'Access-Control-Allow-Methods': 'GET, POST, PATCH, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, x-admin-secret',
  };
}

export function jsonResponse(
  data: unknown,
  status = 200,
  env?: Env,
  extraHeaders?: Record<string, string>,
): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      ...(env ? corsHeaders(env) : {}),
      ...extraHeaders,
    },
  });
}

export function errorResponse(
  status: number,
  error: string,
  env?: Env,
  extra?: Record<string, unknown>,
): Response {
  return jsonResponse({ ok: false, error, ...extra }, status, env);
}

export async function readJsonBody<T = Record<string, unknown>>(
  request: Request,
): Promise<{ ok: true; data: T } | { ok: false }> {
  try {
    const parsed = await request.json();
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return { ok: false };
    }
    return { ok: true, data: parsed as T };
  } catch {
    return { ok: false };
  }
}

export function logEvent(event: string, details: Record<string, unknown> = {}): void {
  console.log(
    JSON.stringify({
      ts: new Date().toISOString(),
      event,
      ...details,
    }),
  );
}
