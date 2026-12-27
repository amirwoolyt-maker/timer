import { corsHeaders, errorResponse, jsonResponse, logEvent } from './http';
import {
  handleForgotPassword,
  handleGetMe,
  handleLogin,
  handleRegister,
  handleResetPassword,
  handleSendCode,
  handleSignOut,
  handleUpdateProfile,
  handleVerifyCode,
} from './routes/auth';
import {
  handleCreateEntry,
  handleDeleteEntry,
  handleListEntries,
} from './routes/entries';
import {
  handleAdminLeaderboardReset,
  handleGetLeaderboard,
  handlePublishLeaderboard,
} from './routes/leaderboard';
import { handleGetSync, handlePostSync } from './routes/sync';
import { Env } from './types';

function safeDecode(value: string): string | null {
  try {
    return decodeURIComponent(value);
  } catch {
    return null;
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(env) });
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, '') || '/';
    const method = request.method.toUpperCase();

    try {
      if (method === 'GET' && path === '/health') {
        await env.DB.prepare('SELECT 1').first();
        return jsonResponse({ ok: true, service: 'rahyar-api', db: 'ok' }, 200, env);
      }

      // Auth routes
      if (method === 'POST' && path === '/auth/register') {
        return await handleRegister(request, env);
      }
      if (method === 'POST' && path === '/auth/login') {
        return await handleLogin(request, env);
      }
      if (method === 'POST' && path === '/auth/forgot-password') {
        return await handleForgotPassword(request, env);
      }
      if (method === 'POST' && path === '/auth/reset-password') {
        return await handleResetPassword(request, env);
      }
      if (method === 'POST' && path === '/auth/send-code') {
        return await handleSendCode(request, env);
      }
      if (method === 'POST' && path === '/auth/verify-code') {
        return await handleVerifyCode(request, env);
      }
      if (method === 'GET' && path === '/auth/me') {
        return await handleGetMe(request, env);
      }
      if (method === 'PATCH' && path === '/auth/profile') {
        return await handleUpdateProfile(request, env);
      }
      if (method === 'POST' && path === '/auth/sign-out') {
        return await handleSignOut(request, env);
      }

      // Cross-device D1 Sync routes
      if (method === 'GET' && path === '/sync') {
        return await handleGetSync(request, env);
      }
      if (method === 'POST' && path === '/sync') {
        return await handlePostSync(request, env);
      }

      // Leaderboard routes
      if (method === 'POST' && path === '/leaderboard/publish') {
        return await handlePublishLeaderboard(request, env);
      }
      if (method === 'POST' && path === '/admin/leaderboard/reset') {
        return await handleAdminLeaderboardReset(request, env);
      }
      if (method === 'GET' && path.startsWith('/leaderboard/')) {
        const boardId = safeDecode(path.slice('/leaderboard/'.length));
        if (boardId === null) {
          return errorResponse(400, 'Invalid URL encoding', env);
        }
        if (!boardId || boardId.includes('/')) {
          return errorResponse(404, 'Not found', env);
        }
        return await handleGetLeaderboard(request, env, boardId);
      }

      // Entries CRUD routes: /entries/:collection and /entries/:collection/:id
      if (path.startsWith('/entries/')) {
        const rest = path.slice('/entries/'.length);
        const parts = rest.split('/');
        if (parts.length === 1 && parts[0]) {
          const collection = safeDecode(parts[0]);
          if (collection === null) {
            return errorResponse(400, 'Invalid URL encoding', env);
          }
          if (method === 'GET') {
            return await handleListEntries(request, env, collection);
          }
          if (method === 'POST') {
            return await handleCreateEntry(request, env, collection);
          }
        } else if (parts.length === 2 && parts[0] && parts[1]) {
          const collection = safeDecode(parts[0]);
          const entryId = safeDecode(parts[1]);
          if (collection === null || entryId === null) {
            return errorResponse(400, 'Invalid URL encoding', env);
          }
          if (method === 'DELETE') {
            return await handleDeleteEntry(request, env, collection, entryId);
          }
        }
      }

      return errorResponse(404, 'Not found', env);
    } catch (err) {
      logEvent('unhandled_error', {
        method,
        path,
        error: err instanceof Error ? err.message : String(err),
      });
      return errorResponse(500, 'Internal server error', env);
    }
  },
};
