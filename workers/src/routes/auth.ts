import {
  authenticateRequest,
  extractBearerToken,
  parseProfileJson,
  toPublicUser,
} from '../authMiddleware';
import {
  constantTimeEqual,
  generateOtpCode,
  generateSaltHex,
  generateSessionToken,
  hashPassword,
  sha256Hex,
  verifyPassword,
} from '../crypto';
import { errorResponse, jsonResponse, logEvent, readJsonBody } from '../http';
import { maskProfanity } from '../profanity';
import { Env, OtpChallengeRow, UserRow } from '../types';
import {
  normalizeEmail,
  normalizeEmailCode,
  validEmail,
  validateAndMergeProfile,
} from '../validation';

const OTP_TTL_SECONDS = 10 * 60; // 10 minutes
const OTP_COOLDOWN_SECONDS = 60; // 1 request per 60s per email
const OTP_WINDOW_SECONDS = 15 * 60; // max 5 requests per 15 minutes
const OTP_MAX_PER_WINDOW = 5;
const OTP_MAX_ATTEMPTS = 5;
const SESSION_TTL_SECONDS = 30 * 24 * 60 * 60; // 30 days

async function hashOtpCode(email: string, code: string, env: Env): Promise<string> {
  const pepper = env.OTP_PEPPER ?? '';
  return sha256Hex(`otp:${pepper}:${email}:${code}`);
}

export async function handleSendCode(request: Request, env: Env): Promise<Response> {
  const bodyResult = await readJsonBody<{ email?: unknown }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const email = normalizeEmail(String(bodyResult.data.email ?? ''));
  if (!validEmail(email)) {
    return errorResponse(400, 'Invalid email address', env);
  }

  const nowSec = Math.floor(Date.now() / 1000);

  // Rate-limit: check most recent challenge & count in 15-minute window
  const recent = await env.DB.prepare(
    'SELECT created_at FROM otp_challenges WHERE email = ? AND created_at > ? ORDER BY created_at DESC',
  )
    .bind(email, nowSec - OTP_WINDOW_SECONDS)
    .all<{ created_at: number }>();

  const rows = recent.results ?? [];
  if (rows.length > 0 && nowSec - rows[0].created_at < OTP_COOLDOWN_SECONDS) {
    return errorResponse(429, 'Please wait before requesting another code', env);
  }
  if (rows.length >= OTP_MAX_PER_WINDOW) {
    return errorResponse(429, 'Too many OTP requests; try again later', env);
  }

  const code = generateOtpCode();
  const codeHash = await hashOtpCode(email, code, env);
  const challengeId = crypto.randomUUID();
  const expiresAt = nowSec + OTP_TTL_SECONDS;

  await env.DB.prepare(
    'INSERT INTO otp_challenges (id, email, code_hash, expires_at, attempts, created_at) VALUES (?, ?, ?, ?, 0, ?)',
  )
    .bind(challengeId, email, codeHash, expiresAt, nowSec)
    .run();

  if (env.RESEND_API_KEY) {
    try {
      const resendRes = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${env.RESEND_API_KEY}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: env.RESEND_FROM_EMAIL || 'Rahyar <onboarding@resend.dev>',
          to: [email],
          subject: 'کد ورود راهیار (Rahyar Verification Code)',
          text: `کد تایید شما: ${code}\nاین کد تا ۱۰ دقیقه معتبر است.\n\nYour Rahyar verification code: ${code}\nValid for 10 minutes.`,
        }),
      });
      if (!resendRes.ok) {
        const errText = await resendRes.text();
        logEvent('otp_resend_failed', { status: resendRes.status, errText });
        await env.DB.prepare('DELETE FROM otp_challenges WHERE id = ?')
          .bind(challengeId)
          .run();
        return errorResponse(502, 'Failed to deliver verification email', env);
      }
      logEvent('otp_sent_resend', { emailDomain: email.split('@')[1] ?? '' });
      return jsonResponse({ ok: true, challengeId, delivery: 'email' }, 200, env);
    } catch (err) {
      logEvent('otp_resend_error', { error: String(err) });
      await env.DB.prepare('DELETE FROM otp_challenges WHERE id = ?')
        .bind(challengeId)
        .run();
      return errorResponse(502, 'Email delivery service unavailable', env);
    }
  }

  if (env.DEV_OTP_ECHO === 'true') {
    logEvent('otp_dev_echo', { emailDomain: email.split('@')[1] ?? '' });
    return jsonResponse({ ok: true, challengeId, devCode: code }, 200, env);
  }

  logEvent('otp_pending_email_config', { emailDomain: email.split('@')[1] ?? '' });
  return jsonResponse(
    { ok: true, challengeId, delivery: 'pending_email_config' },
    200,
    env,
  );
}

export async function handleVerifyCode(request: Request, env: Env): Promise<Response> {
  const bodyResult = await readJsonBody<{
    email?: unknown;
    code?: unknown;
    challengeId?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const email = normalizeEmail(String(bodyResult.data.email ?? ''));
  const code = normalizeEmailCode(String(bodyResult.data.code ?? ''));
  const challengeId =
    typeof bodyResult.data.challengeId === 'string'
      ? bodyResult.data.challengeId.trim()
      : '';

  if (!validEmail(email) || !/^\d{6}$/.test(code)) {
    return errorResponse(400, 'Invalid email or 6-digit code', env);
  }

  const nowSec = Math.floor(Date.now() / 1000);

  const challenge = challengeId
    ? await env.DB.prepare(
        'SELECT id, email, code_hash, expires_at, attempts, created_at FROM otp_challenges WHERE id = ? AND email = ? LIMIT 1',
      )
        .bind(challengeId, email)
        .first<OtpChallengeRow>()
    : await env.DB.prepare(
        'SELECT id, email, code_hash, expires_at, attempts, created_at FROM otp_challenges WHERE email = ? ORDER BY created_at DESC LIMIT 1',
      )
        .bind(email)
        .first<OtpChallengeRow>();

  if (!challenge || challenge.expires_at <= nowSec) {
    return errorResponse(401, 'Invalid or expired verification code', env);
  }

  if (challenge.attempts >= OTP_MAX_ATTEMPTS) {
    return errorResponse(429, 'Too many failed attempts; request a new code', env);
  }

  const expectedHash = await hashOtpCode(email, code, env);
  if (!constantTimeEqual(challenge.code_hash, expectedHash)) {
    await env.DB.prepare(
      'UPDATE otp_challenges SET attempts = attempts + 1 WHERE id = ?',
    )
      .bind(challenge.id)
      .run();
    return errorResponse(401, 'Invalid or expired verification code', env);
  }

  // Consume challenge atomically so it cannot be replayed
  const consumed = await env.DB.prepare('DELETE FROM otp_challenges WHERE id = ?')
    .bind(challenge.id)
    .run();
  if ((consumed.meta?.changes ?? 0) === 0) {
    return errorResponse(401, 'Invalid or expired verification code', env);
  }

  const nowIso = new Date().toISOString();
  let user = await env.DB.prepare(
    'SELECT id, email, name, role, profile_json, created_at, updated_at FROM users WHERE email = ? LIMIT 1',
  )
    .bind(email)
    .first<UserRow>();

  if (!user) {
    const newId = crypto.randomUUID();
    await env.DB.prepare(
      'INSERT INTO users (id, email, name, role, profile_json, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
    )
      .bind(newId, email, 'همراه راهیار', 'user', '{}', nowIso, nowIso)
      .run();

    user = {
      id: newId,
      email,
      name: 'همراه راهیار',
      role: 'user',
      profile_json: '{}',
      created_at: nowIso,
      updated_at: nowIso,
    };
  }

  const token = generateSessionToken();
  const tokenHash = await sha256Hex(token);
  const sessionExpiresAt = nowSec + SESSION_TTL_SECONDS;

  await env.DB.prepare(
    'INSERT INTO sessions (token_hash, user_id, expires_at, created_at) VALUES (?, ?, ?, ?)',
  )
    .bind(tokenHash, user.id, sessionExpiresAt, nowSec)
    .run();

  return jsonResponse(
    {
      ok: true,
      token,
      user: toPublicUser(user),
    },
    200,
    env,
  );
}

export async function handleGetMe(request: Request, env: Env): Promise<Response> {
  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }
  return jsonResponse({ ok: true, user: toPublicUser(auth.user) }, 200, env);
}

export async function handleUpdateProfile(
  request: Request,
  env: Env,
): Promise<Response> {
  const auth = await authenticateRequest(request, env);
  if (!auth) {
    return errorResponse(401, 'Authentication required', env);
  }

  const bodyResult = await readJsonBody<Record<string, unknown>>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const existingProfile = parseProfileJson(auth.user.profile_json);
  const merged = validateAndMergeProfile({
    existingProfile,
    existingName: auth.user.name,
    patch: bodyResult.data,
  });

  if (!merged.ok) {
    return errorResponse(
      merged.status,
      merged.error,
      env,
      merged.remainingDays !== undefined
        ? { remainingDays: merged.remainingDays }
        : undefined,
    );
  }

  const nowIso = new Date().toISOString();
  const profileJson = JSON.stringify(merged.profile);

  await env.DB.prepare(
    'UPDATE users SET name = ?, profile_json = ?, updated_at = ? WHERE id = ?',
  )
    .bind(merged.name, profileJson, nowIso, auth.user.id)
    .run();

  const updated: UserRow = {
    ...auth.user,
    name: merged.name,
    profile_json: profileJson,
    updated_at: nowIso,
  };

  return jsonResponse({ ok: true, user: toPublicUser(updated) }, 200, env);
}

export async function handleSignOut(request: Request, env: Env): Promise<Response> {
  const token = extractBearerToken(request);
  if (!token) {
    return errorResponse(401, 'Authentication required', env);
  }

  const tokenHash = await sha256Hex(token);
  await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?')
    .bind(tokenHash)
    .run();

  return jsonResponse({ ok: true }, 200, env);
}

const PASSWORD_MIN_LENGTH = 8;
const PASSWORD_MAX_LENGTH = 128;
const RESET_TTL_SECONDS = 15 * 60;
const RESET_MAX_ATTEMPTS = 5;

async function issueSession(userId: string, env: Env): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const token = generateSessionToken();
  const tokenHash = await sha256Hex(token);
  await env.DB.prepare(
    'INSERT INTO sessions (token_hash, user_id, expires_at, created_at) VALUES (?, ?, ?, ?)',
  )
    .bind(tokenHash, userId, nowSec + SESSION_TTL_SECONDS, nowSec)
    .run();
  return token;
}

export async function handleRegister(request: Request, env: Env): Promise<Response> {
  const bodyResult = await readJsonBody<{
    email?: unknown;
    password?: unknown;
    name?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const email = normalizeEmail(String(bodyResult.data.email ?? ''));
  const password =
    typeof bodyResult.data.password === 'string' ? bodyResult.data.password : '';
  const rawName =
    typeof bodyResult.data.name === 'string' ? bodyResult.data.name.trim() : '';

  if (!validEmail(email)) {
    return errorResponse(400, 'Invalid email address', env);
  }
  if (password.length < PASSWORD_MIN_LENGTH || password.length > PASSWORD_MAX_LENGTH) {
    return errorResponse(400, 'Password must be at least 8 characters', env);
  }

  const existing = await env.DB.prepare(
    'SELECT id FROM users WHERE email = ? LIMIT 1',
  )
    .bind(email)
    .first<{ id: string }>();
  if (existing) {
    return errorResponse(409, 'Email is already registered', env);
  }

  const safeName = rawName
    ? maskProfanity(rawName.slice(0, 60))
    : 'همراه راهیار';
  const salt = generateSaltHex(16);
  const passwordHash = await hashPassword(password, salt);
  const nowIso = new Date().toISOString();
  const newId = crypto.randomUUID();
  const initialProfile = rawName ? JSON.stringify({ name: safeName }) : '{}';

  await env.DB.prepare(
    'INSERT INTO users (id, email, name, role, profile_json, created_at, updated_at, password_hash, password_salt, email_verified) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0)',
  )
    .bind(
      newId,
      email,
      safeName,
      'user',
      initialProfile,
      nowIso,
      nowIso,
      passwordHash,
      salt,
    )
    .run();

  const user: UserRow = {
    id: newId,
    email,
    name: safeName,
    role: 'user',
    profile_json: initialProfile,
    created_at: nowIso,
    updated_at: nowIso,
  };
  const token = await issueSession(newId, env);
  logEvent('auth_register', { emailDomain: email.split('@')[1] ?? '' });

  return jsonResponse({ ok: true, token, user: toPublicUser(user) }, 201, env);
}

export async function handleLogin(request: Request, env: Env): Promise<Response> {
  const bodyResult = await readJsonBody<{
    email?: unknown;
    password?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const email = normalizeEmail(String(bodyResult.data.email ?? ''));
  const password =
    typeof bodyResult.data.password === 'string' ? bodyResult.data.password : '';

  if (!validEmail(email) || !password) {
    return errorResponse(400, 'Invalid email or password', env);
  }

  const user = await env.DB.prepare(
    'SELECT id, email, name, role, profile_json, created_at, updated_at, password_hash, password_salt FROM users WHERE email = ? LIMIT 1',
  )
    .bind(email)
    .first<UserRow>();

  if (!user || !user.password_hash || !user.password_salt) {
    return errorResponse(401, 'Invalid email or password', env);
  }

  const valid = await verifyPassword(password, user.password_salt, user.password_hash);
  if (!valid) {
    return errorResponse(401, 'Invalid email or password', env);
  }

  const token = await issueSession(user.id, env);
  logEvent('auth_login', { emailDomain: email.split('@')[1] ?? '' });

  return jsonResponse({ ok: true, token, user: toPublicUser(user) }, 200, env);
}

export async function handleForgotPassword(
  request: Request,
  env: Env,
): Promise<Response> {
  const bodyResult = await readJsonBody<{ email?: unknown }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const email = normalizeEmail(String(bodyResult.data.email ?? ''));
  if (!validEmail(email)) {
    return errorResponse(400, 'Invalid email address', env);
  }

  const user = await env.DB.prepare(
    'SELECT id, email FROM users WHERE email = ? LIMIT 1',
  )
    .bind(email)
    .first<{ id: string; email: string }>();

  // Avoid leaking account existence when real email delivery is configured.
  if (!user) {
    if (env.RESEND_API_KEY) {
      return jsonResponse({ ok: true, delivery: 'email' }, 200, env);
    }
    return jsonResponse(
      { ok: true, delivery: 'pending_email_config' },
      200,
      env,
    );
  }

  const code = generateOtpCode();
  const codeHash = await hashOtpCode(email, code, env);
  const nowSec = Math.floor(Date.now() / 1000);
  const expiresAt = nowSec + RESET_TTL_SECONDS;

  await env.DB.prepare(
    'UPDATE users SET reset_code_hash = ?, reset_expires_at = ?, reset_attempts = 0 WHERE id = ?',
  )
    .bind(codeHash, expiresAt, user.id)
    .run();

  if (env.RESEND_API_KEY) {
    try {
      const resendRes = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${env.RESEND_API_KEY}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: env.RESEND_FROM_EMAIL || 'Rahyar <onboarding@resend.dev>',
          to: [email],
          subject: 'بازیابی رمز عبور راهیار (Rahyar Password Reset)',
          text: `کد بازیابی رمز عبور شما: ${code}\nاین کد تا ۱۵ دقیقه معتبر است.\n\nYour Rahyar password reset code: ${code}\nValid for 15 minutes.`,
        }),
      });
      if (!resendRes.ok) {
        logEvent('reset_resend_failed', { status: resendRes.status });
        return errorResponse(502, 'Failed to deliver reset email', env);
      }
      return jsonResponse({ ok: true, delivery: 'email' }, 200, env);
    } catch (err) {
      logEvent('reset_resend_error', { error: String(err) });
      return errorResponse(502, 'Email delivery service unavailable', env);
    }
  }

  if (env.DEV_OTP_ECHO === 'true') {
    return jsonResponse({ ok: true, devCode: code }, 200, env);
  }

  return jsonResponse({ ok: true, delivery: 'pending_email_config' }, 200, env);
}

export async function handleResetPassword(
  request: Request,
  env: Env,
): Promise<Response> {
  const bodyResult = await readJsonBody<{
    email?: unknown;
    code?: unknown;
    newPassword?: unknown;
  }>(request);
  if (!bodyResult.ok) {
    return errorResponse(400, 'Invalid JSON body', env);
  }

  const email = normalizeEmail(String(bodyResult.data.email ?? ''));
  const code = normalizeEmailCode(String(bodyResult.data.code ?? ''));
  const newPassword =
    typeof bodyResult.data.newPassword === 'string'
      ? bodyResult.data.newPassword
      : '';

  if (!validEmail(email) || !/^\d{6}$/.test(code)) {
    return errorResponse(400, 'Invalid email or 6-digit code', env);
  }
  if (
    newPassword.length < PASSWORD_MIN_LENGTH ||
    newPassword.length > PASSWORD_MAX_LENGTH
  ) {
    return errorResponse(400, 'Password must be at least 8 characters', env);
  }

  const nowSec = Math.floor(Date.now() / 1000);
  const user = await env.DB.prepare(
    'SELECT id, email, name, role, profile_json, created_at, updated_at, reset_code_hash, reset_expires_at, reset_attempts FROM users WHERE email = ? LIMIT 1',
  )
    .bind(email)
    .first<UserRow>();

  if (
    !user ||
    !user.reset_code_hash ||
    !user.reset_expires_at ||
    user.reset_expires_at <= nowSec
  ) {
    return errorResponse(401, 'Invalid or expired reset code', env);
  }
  if ((user.reset_attempts ?? 0) >= RESET_MAX_ATTEMPTS) {
    return errorResponse(429, 'Too many failed attempts; request a new code', env);
  }

  const expectedHash = await hashOtpCode(email, code, env);
  if (!constantTimeEqual(user.reset_code_hash, expectedHash)) {
    await env.DB.prepare(
      'UPDATE users SET reset_attempts = reset_attempts + 1 WHERE id = ?',
    )
      .bind(user.id)
      .run();
    return errorResponse(401, 'Invalid or expired reset code', env);
  }

  const salt = generateSaltHex(16);
  const passwordHash = await hashPassword(newPassword, salt);
  const nowIso = new Date().toISOString();

  await env.DB.prepare(
    'UPDATE users SET password_hash = ?, password_salt = ?, reset_code_hash = NULL, reset_expires_at = NULL, reset_attempts = 0, updated_at = ? WHERE id = ?',
  )
    .bind(passwordHash, salt, nowIso, user.id)
    .run();

  // Invalidate previous sessions on password reset
  await env.DB.prepare('DELETE FROM sessions WHERE user_id = ?')
    .bind(user.id)
    .run();

  const token = await issueSession(user.id, env);
  return jsonResponse({ ok: true, token, user: toPublicUser(user) }, 200, env);
}
