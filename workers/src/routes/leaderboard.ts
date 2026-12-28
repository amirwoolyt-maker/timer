import { authenticateRequest } from '../authMiddleware';
import { constantTimeEqual } from '../crypto';
import { errorResponse, jsonResponse, readJsonBody } from '../http';
import { maskProfanity } from '../profanity';
import { Env, LeaderboardResetRow, LeaderboardScoreRow } from '../types';
import { MAX_SCORE_HOURS } from '../validation';

const LEADERBOARD_LIMIT = 10;

export async function handleGetLeaderboard(
  request: Request,
  env: Env,
  boardId: string,
): Promise<Response> {
  const cleanBoardId = boardId.trim();
  if (!cleanBoardId || cleanBoardId.length > 80) {
    return errorResponse(400, 'Invalid boardId', env);
  }

  const auth = await authenticateRequest(request, env);
  const currentUserId = auth?.user.id ?? null;

  const topResult = await env.DB.prepare(
    `SELECT board_id, user_id, user_name, hours, updated_at
     FROM leaderboard_scores
     WHERE board_id = ? AND hours > 0
     ORDER BY hours DESC, updated_at ASC
     LIMIT ?`,
  )
    .bind(cleanBoardId, LEADERBOARD_LIMIT)
    .all<LeaderboardScoreRow>();

  const entries = (topResult.results ?? []).map((row) => ({
    userId: row.user_id,
    boardId: row.board_id,
    displayName: maskProfanity(row.user_name),
    hours: row.hours,
    updatedAt: row.updated_at,
    isCurrentUser: currentUserId !== null && currentUserId === row.user_id,
  }));

  let resetNotice: {
    boardId: string;
    userId: string;
    reason: string;
    resetBy: string;
    createdAt: string;
  } | null = null;

  if (currentUserId) {
    const resetRow = await env.DB.prepare(
      `SELECT id, board_id, user_id, reason, reset_by, created_at
       FROM leaderboard_resets
       WHERE board_id = ? AND user_id = ?
       ORDER BY created_at DESC
       LIMIT 1`,
    )
      .bind(cleanBoardId, currentUserId)
      .first<LeaderboardResetRow>();

    if (resetRow) {
      resetNotice = {
        boardId: resetRow.board_id,
        userId: resetRow.user_id,
        reason: resetRow.reason,
        resetBy: resetRow.reset_by,
        createdAt: resetRow.created_at,
      };
    }
  }

  return jsonResponse(
    {
      ok: true,
      boardId: cleanBoardId,
      entries,
      resetNotice,
    },
    200,
    env,
  );
}

export async function handlePublishLeaderboard(
  request: Request,
  env: Env,
): Promise<Response> {
  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }

  const bodyResult = await readJsonBody<{
    boardId?: unknown;
    hours?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const boardId = String(bodyResult.data.boardId ?? '').trim();
  if (!boardId || boardId.length > 80) {
    return errorResponse(400, 'Invalid boardId', env);
  }

  const hours = bodyResult.data.hours;
  if (
    typeof hours !== 'number' ||
    !Number.isInteger(hours) ||
    hours < 1 ||
    hours > MAX_SCORE_HOURS
  ) {
    return errorResponse(
      400,
      `hours must be a whole integer between 1 and ${MAX_SCORE_HOURS}`,
      env,
    );
  }

  const latestReset = await env.DB.prepare(
    `SELECT created_at
     FROM leaderboard_resets
     WHERE board_id = ? AND user_id = ?
     ORDER BY created_at DESC
     LIMIT 1`,
  )
    .bind(boardId, auth.user.id)
    .first<{ created_at: string }>();

  if (latestReset) {
    const resetMs = Date.parse(latestReset.created_at);
    if (!Number.isNaN(resetMs)) {
      const elapsedHours = Math.max(0, (Date.now() - resetMs) / (60 * 60 * 1000));
      const maxAllowedAfterReset = Math.max(1, Math.floor(elapsedHours) + 1);
      if (hours > maxAllowedAfterReset) {
        return errorResponse(
          403,
          'Score was recently reset; only newly earned hours may be published',
          env,
          { resetAt: latestReset.created_at, maxAllowedHours: maxAllowedAfterReset },
        );
      }
    }
  }

  const safeName = maskProfanity(auth.user.name) || 'همراه راهیار';
  const nowIso = new Date().toISOString();

  await env.DB.prepare(
    `INSERT INTO leaderboard_scores (board_id, user_id, user_name, hours, updated_at)
     VALUES (?, ?, ?, ?, ?)
     ON CONFLICT(board_id, user_id) DO UPDATE SET
       user_name = excluded.user_name,
       hours = excluded.hours,
       updated_at = excluded.updated_at`,
  )
    .bind(boardId, auth.user.id, safeName, hours, nowIso)
    .run();

  return jsonResponse(
    {
      ok: true,
      entry: {
        userId: auth.user.id,
        boardId,
        displayName: safeName,
        hours,
        updatedAt: nowIso,
        isCurrentUser: true,
      },
    },
    200,
    env,
  );
}

export async function handleAdminLeaderboardReset(
  request: Request,
  env: Env,
): Promise<Response> {
  const adminSecretHeader = request.headers.get('x-admin-secret') ?? '';
  const hasValidAdminSecret =
    Boolean(env.ADMIN_SECRET) &&
    adminSecretHeader.length > 0 &&
    constantTimeEqual(adminSecretHeader, env.ADMIN_SECRET!);

  let resetBy = 'admin_secret';
  if (!hasValidAdminSecret) {
    const auth = await authenticateRequest(request, env);
    if (!auth) {
      return errorResponse(401, 'Authentication required', env);
    }
    if (auth.user.role !== 'admin') {
      return errorResponse(403, 'Admin privileges required', env);
    }
    resetBy = auth.user.id;
  }

  const bodyResult = await readJsonBody<{
    boardId?: unknown;
    userId?: unknown;
    reason?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const boardId = String(bodyResult.data.boardId ?? 'pomodoro').trim();
  const targetUserId = String(bodyResult.data.userId ?? '').trim();
  const reason = String(bodyResult.data.reason ?? '').trim().slice(0, 240);

  if (!boardId || boardId.length > 80 || !targetUserId || !reason) {
    return errorResponse(400, 'boardId, userId, and reason are required', env);
  }

  const nowIso = new Date().toISOString();
  const resetId = crypto.randomUUID();

  // Look up target user's display name if available
  const targetUser = await env.DB.prepare(
    'SELECT name FROM users WHERE id = ? LIMIT 1',
  )
    .bind(targetUserId)
    .first<{ name: string }>();
  const safeName = maskProfanity(targetUser?.name ?? 'همراه راهیار') || 'همراه راهیار';

  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO leaderboard_scores (board_id, user_id, user_name, hours, updated_at)
       VALUES (?, ?, ?, 0, ?)
       ON CONFLICT(board_id, user_id) DO UPDATE SET
         hours = 0,
         updated_at = excluded.updated_at`,
    ).bind(boardId, targetUserId, safeName, nowIso),
    env.DB.prepare(
      `INSERT INTO leaderboard_resets (id, board_id, user_id, reason, reset_by, created_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
    ).bind(resetId, boardId, targetUserId, reason, resetBy, nowIso),
  ]);

  return jsonResponse(
    {
      ok: true,
      reset: {
        id: resetId,
        boardId,
        userId: targetUserId,
        reason,
        resetBy,
        createdAt: nowIso,
      },
    },
    200,
    env,
  );
}
