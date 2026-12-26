import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest';
import worker from '../src/index';
import {
  constantTimeEqual,
  deterministicPairId,
  generateOtpCode,
  generateSessionToken,
} from '../src/crypto';
import { maskProfanity } from '../src/profanity';
import {
  MAX_SCORE_HOURS,
  MAX_SCORE_MINUTES,
  normalizeEmailCode,
  validateAndMergeProfile,
  validateEntryPayloadSync,
  ValidationError,
} from '../src/validation';
import { Env } from '../src/types';
import { MockD1Database } from './mockD1';

function createEnv(overrides: Partial<Env> = {}): { env: Env; mockDb: MockD1Database } {
  const mockDb = new MockD1Database(true);
  const env: Env = {
    DB: mockDb as unknown as D1Database,
    DEV_OTP_ECHO: 'true',
    ADMIN_SECRET: 'super-secret-admin-key',
    OTP_PEPPER: 'test-pepper',
    ...overrides,
  };
  return { env, mockDb };
}

async function req(
  env: Env,
  path: string,
  init: RequestInit = {},
): Promise<{ status: number; body: Record<string, any> }> {
  const request = new Request(`https://api.rahyar.test${path}`, init);
  const response = await worker.fetch(request, env);
  const body = (await response.json()) as Record<string, any>;
  return { status: response.status, body };
}

async function signInUser(
  env: Env,
  email: string,
): Promise<{ token: string; user: Record<string, any> }> {
  const sendRes = await req(env, '/auth/send-code', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email }),
  });
  expect(sendRes.status).toBe(200);
  expect(sendRes.body.devCode).toMatch(/^\d{6}$/);

  const verifyRes = await req(env, '/auth/verify-code', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email,
      code: sendRes.body.devCode,
      challengeId: sendRes.body.challengeId,
    }),
  });
  expect(verifyRes.status).toBe(200);
  return { token: verifyRes.body.token, user: verifyRes.body.user };
}

describe('Profanity & Validation unit tests', () => {
  it('masks Persian, English, and obfuscated profanity while preserving safe words', () => {
    expect(maskProfanity('کنکور و کلاس کامپیوتر')).toBe('کنکور و کلاس کامپیوتر');
    expect(maskProfanity('class classic grass')).toBe('class classic grass');
    expect(maskProfanity('سلام کصکش')).toBe('سلام ****');
    expect(maskProfanity('f u c k')).toBe('****');
    expect(maskProfanity('sh1t happens')).toBe('**** happens');
    expect(maskProfanity('کـیـر')).toBe('*****');
  });

  it('produces deterministic UUIDv5 matching Python uuid.uuid5(NAMESPACE_OID)', async () => {
    const id1 = await deterministicPairId('user-1', 'post-42');
    const id2 = await deterministicPairId('user-1', 'post-42');
    const id3 = await deterministicPairId('user-2', 'post-42');
    expect(id1).toBe(id2);
    expect(id1).not.toBe(id3);
    expect(id1).toBe('774480d9-09e0-55ba-a2d0-a22da353317d');
  });

  it('normalizes Persian/Arabic digits in OTP codes', () => {
    expect(normalizeEmailCode('۱۲۳۴۵۶')).toBe('123456');
    expect(normalizeEmailCode('١٢ ٣ ٤٥٦')).toBe('123456');
  });

  it('uses constantTimeEqual and secure generators', () => {
    expect(constantTimeEqual('abc123', 'abc123')).toBe(true);
    expect(constantTimeEqual('abc123', 'abc124')).toBe(false);
    expect(constantTimeEqual('abc', 'abcd')).toBe(false);
    expect(generateOtpCode()).toMatch(/^\d{6}$/);
    expect(generateSessionToken().length).toBeGreaterThanOrEqual(40);
  });

  it('validates scores (JSON whole-hours and legacy minutes) and collections', () => {
    const jsonScore = validateEntryPayloadSync({
      collection: 'scores',
      ownerId: 'u1',
      body: JSON.stringify({ boardId: 'pomodoro', hours: 12, track: 'فنی' }),
      parentId: '',
    });
    expect(jsonScore.parentId).toBe('pomodoro');
    expect(JSON.parse(jsonScore.body).hours).toBe(12);

    const legacyScore = validateEntryPayloadSync({
      collection: 'scores',
      ownerId: 'u1',
      body: String(MAX_SCORE_MINUTES),
      parentId: '',
    });
    expect(legacyScore.body).toBe(String(MAX_SCORE_MINUTES));

    expect(() =>
      validateEntryPayloadSync({
        collection: 'scores',
        ownerId: 'u1',
        body: String(MAX_SCORE_MINUTES + 1),
        parentId: '',
      }),
    ).toThrow(ValidationError);

    expect(() =>
      validateEntryPayloadSync({
        collection: 'scores',
        ownerId: 'u1',
        body: JSON.stringify({ boardId: 'pomodoro', hours: MAX_SCORE_HOURS + 1 }),
        parentId: '',
      }),
    ).toThrow(ValidationError);

    expect(() =>
      validateEntryPayloadSync({
        collection: 'unknown_col',
        ownerId: 'u1',
        body: 'hi',
        parentId: '',
      }),
    ).toThrow(ValidationError);
  });

  it('enforces 30-day lock on age, grade, gender, track', () => {
    const t0 = new Date('2026-01-01T00:00:00Z');
    const first = validateAndMergeProfile({
      existingProfile: {},
      existingName: 'علی',
      patch: { name: 'علی', age: 17, grade: '12', gender: 'male', track: 'ریاضی' },
      now: t0,
    });
    expect(first.ok).toBe(true);
    if (!first.ok) return;

    // 5 days later: updating non-locked bio is allowed, locked grade is blocked
    const t5 = new Date('2026-01-06T00:00:00Z');
    const bioOnly = validateAndMergeProfile({
      existingProfile: first.profile,
      existingName: first.name,
      patch: { bio: 'هدف کنکور' },
      now: t5,
    });
    expect(bioOnly.ok).toBe(true);

    const lockedFail = validateAndMergeProfile({
      existingProfile: first.profile,
      existingName: first.name,
      patch: { grade: '11' },
      now: t5,
    });
    expect(lockedFail.ok).toBe(false);
    if (!lockedFail.ok) {
      expect(lockedFail.status).toBe(403);
      expect(lockedFail.remainingDays).toBe(25);
    }

    // 31 days later: locked field update succeeds
    const t31 = new Date('2026-02-01T00:00:00Z');
    const unlockedOk = validateAndMergeProfile({
      existingProfile: first.profile,
      existingName: first.name,
      patch: { grade: 'student', track: 'مهندسی کامپیوتر' },
      now: t31,
    });
    expect(unlockedOk.ok).toBe(true);
  });
});

describe('Worker HTTP integration tests', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('GET /health checks D1 connectivity', async () => {
    const { env } = createEnv();
    const res = await req(env, '/health');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ ok: true, service: 'rahyar-api', db: 'ok' });
  });

  it('handles OTP send-code delivery modes (pending_email_config, devCode, Resend)', async () => {
    // 1. No RESEND_API_KEY and no DEV_OTP_ECHO
    const { env: prodNoKey } = createEnv({ DEV_OTP_ECHO: undefined });
    const r1 = await req(prodNoKey, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'student@example.com' }),
    });
    expect(r1.status).toBe(200);
    expect(r1.body.delivery).toBe('pending_email_config');
    expect(r1.body.devCode).toBeUndefined();

    // 2. Rate-limit immediate second request
    const rRate = await req(prodNoKey, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'student@example.com' }),
    });
    expect(rRate.status).toBe(429);

    // 3. Resend API configured
    const fetchMock = vi.spyOn(globalThis, 'fetch').mockResolvedValue(
      new Response(JSON.stringify({ id: 'email_123' }), { status: 200 }),
    );
    const { env: withResend } = createEnv({ RESEND_API_KEY: 're_test_123' });
    const r2 = await req(withResend, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'student@example.com' }),
    });
    expect(r2.status).toBe(200);
    expect(r2.body.delivery).toBe('email');
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('enforces max 5 OTP verification attempts and supports /auth/me, /auth/profile, /auth/sign-out', async () => {
    const { env } = createEnv();
    const sendRes = await req(env, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'ali@example.com' }),
    });
    const { challengeId, devCode } = sendRes.body;

    for (let i = 0; i < 5; i++) {
      const bad = await req(env, '/auth/verify-code', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: 'ali@example.com', code: '000000', challengeId }),
      });
      expect(bad.status).toBe(401);
    }

    // 6th attempt even with right code is locked
    const locked = await req(env, '/auth/verify-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'ali@example.com', code: devCode, challengeId }),
    });
    expect(locked.status).toBe(429);

    // Fresh user sign-in + profile + sign-out
    const { token } = await signInUser(env, 'sara@example.com');
    const me = await req(env, '/auth/me', {
      headers: { Authorization: `Bearer ${token}` },
    });
    expect(me.status).toBe(200);
    expect(me.body.user.email).toBe('sara@example.com');

    const patch1 = await req(env, '/auth/profile', {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        name: 'سارا',
        age: 18,
        grade: '12',
        gender: 'female',
        track: 'علوم تجربی',
        bio: 'تلاش برای کنکور',
      }),
    });
    expect(patch1.status).toBe(200);
    expect(patch1.body.user.name).toBe('سارا');
    expect(patch1.body.user.profile.track).toBe('علوم تجربی');

    // Locked field change rejected within 30 days
    const patchLocked = await req(env, '/auth/profile', {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ grade: '11' }),
    });
    expect(patchLocked.status).toBe(403);

    // Sign out invalidates token
    const signOut = await req(env, '/auth/sign-out', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
    });
    expect(signOut.status).toBe(200);

    const meAfter = await req(env, '/auth/me', {
      headers: { Authorization: `Bearer ${token}` },
    });
    expect(meAfter.status).toBe(401);
  });

  it('supports entries CRUD, profanity masking, likes dedupe, and owner/admin delete checks', async () => {
    const { env } = createEnv();
    const user1 = await signInUser(env, 'u1@example.com');
    const user2 = await signInUser(env, 'u2@example.com');

    // Create post with profanity
    const postRes = await req(env, '/entries/posts', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user1.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        title: 'تجربه کنکور',
        body: 'امروز ۵ ساعت درس خوندم shit',
      }),
    });
    expect(postRes.status).toBe(201);
    expect(postRes.body.entry.body).toBe('امروز ۵ ساعت درس خوندم ****');
    const postId = postRes.body.id;

    // Duplicate likes from same user produce same deterministic ID
    const like1 = await req(env, '/entries/likes', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user2.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ body: '', parentId: postId }),
    });
    const like2 = await req(env, '/entries/likes', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user2.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ body: '', parentId: postId }),
    });
    expect(like1.status).toBe(201);
    expect(like2.status).toBe(200);
    expect(like1.body.id).toBe(like2.body.id);

    const listLikes = await req(env, `/entries/likes?parentId=${postId}`);
    expect(listLikes.status).toBe(200);
    expect(listLikes.body.entries).toHaveLength(1);

    // User 2 cannot delete User 1's post
    const delForbidden = await req(env, `/entries/posts/${postId}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${user2.token}` },
    });
    expect(delForbidden.status).toBe(403);

    // User 1 can delete their own post
    const delOk = await req(env, `/entries/posts/${postId}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${user1.token}` },
    });
    expect(delOk.status).toBe(200);
  });

  it('enforces whole-hour Top-10 leaderboard and admin reset with reason notice', async () => {
    const { env } = createEnv();

    // Publish 12 users to verify Top-10 limit and ordering
    const users: { token: string; user: Record<string, any> }[] = [];
    for (let i = 1; i <= 12; i++) {
      const u = await signInUser(env, `top${i}@example.com`);
      users.push(u);
      const pub = await req(env, '/leaderboard/publish', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${u.token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ boardId: 'pomodoro', hours: i * 10 }),
      });
      expect(pub.status).toBe(200);
    }

    // Reject fractional or out-of-range hours
    const badHours = await req(env, '/leaderboard/publish', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${users[0].token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ boardId: 'pomodoro', hours: 12.5 }),
    });
    expect(badHours.status).toBe(400);

    const boardRes = await req(env, '/leaderboard/pomodoro', {
      headers: { Authorization: `Bearer ${users[11].token}` },
    });
    expect(boardRes.status).toBe(200);
    expect(boardRes.body.entries).toHaveLength(10);
    expect(boardRes.body.entries[0].hours).toBe(120);
    expect(boardRes.body.entries[0].isCurrentUser).toBe(true);
    expect(boardRes.body.entries[9].hours).toBe(30);
    expect(boardRes.body.resetNotice).toBeNull();

    // Non-admin cannot reset
    const forbiddenReset = await req(env, '/admin/leaderboard/reset', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${users[0].token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        boardId: 'pomodoro',
        userId: users[11].user.id,
        reason: 'تقلب',
      }),
    });
    expect(forbiddenReset.status).toBe(403);

    // Admin reset with x-admin-secret
    const adminReset = await req(env, '/admin/leaderboard/reset', {
      method: 'POST',
      headers: {
        'x-admin-secret': 'super-secret-admin-key',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        boardId: 'pomodoro',
        userId: users[11].user.id,
        reason: 'ثبت زمان غیرواقعی',
      }),
    });
    expect(adminReset.status).toBe(200);

    // Reset user is removed from Top-10 and receives resetNotice
    const afterReset = await req(env, '/leaderboard/pomodoro', {
      headers: { Authorization: `Bearer ${users[11].token}` },
    });
    expect(afterReset.status).toBe(200);
    expect(afterReset.body.entries[0].hours).toBe(110);
    expect(afterReset.body.resetNotice).toMatchObject({
      boardId: 'pomodoro',
      userId: users[11].user.id,
      reason: 'ثبت زمان غیرواقعی',
    });
  });

  it('supports reports/audit_logs, Persian OTP digits, and admin role deletion', async () => {
    const { env, mockDb } = createEnv();
    const sendRes = await req(env, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'admin@example.com' }),
    });
    const toPersian = (s: string) =>
      s.replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[Number(d)]);
    const verifyRes = await req(env, '/auth/verify-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'admin@example.com',
        code: toPersian(sendRes.body.devCode),
      }),
    });
    expect(verifyRes.status).toBe(200);
    const adminToken = verifyRes.body.token;
    mockDb.db
      .prepare("UPDATE users SET role = 'admin' WHERE id = ?")
      .run(verifyRes.body.user.id);

    const regularUser = await signInUser(env, 'member@example.com');
    const reportRes = await req(env, '/entries/reports', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${regularUser.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ body: 'گزارش تخلف' }),
    });
    expect(reportRes.status).toBe(201);

    const auditRes = await req(env, '/entries/audit_logs', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${adminToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ body: 'بررسی شد' }),
    });
    expect(auditRes.status).toBe(201);

    // Admin role can delete regular user's report
    const adminDel = await req(env, `/entries/reports/${reportRes.body.id}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${adminToken}` },
    });
    expect(adminDel.status).toBe(200);
  });

  it('prevents cross-collection ID overwrite, malformed URL 500s, non-string entry body, OTP replay, and Resend failure lockout', async () => {
    const { env } = createEnv();
    const u1 = await signInUser(env, 'owner@example.com');
    const u2 = await signInUser(env, 'attacker@example.com');

    // 1. Cross-collection ID collision must return 409 and preserve original entry
    const post = await req(env, '/entries/posts', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${u1.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ body: 'پست اصلی' }),
    });
    expect(post.status).toBe(201);

    const hijack = await req(env, '/entries/comments', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${u2.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        id: post.body.id,
        parentId: 'some-parent',
        body: 'hijacked!',
      }),
    });
    expect(hijack.status).toBe(409);

    const postsAfter = await req(env, '/entries/posts');
    expect(postsAfter.body.entries[0].body).toBe('پست اصلی');

    // 2. Non-string body is rejected with 400 instead of coercing "[object Object]"
    const badBody = await req(env, '/entries/posts', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${u1.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ body: { nested: 1 } }),
    });
    expect(badBody.status).toBe(400);

    // 3. Malformed percent-encoding returns 400 instead of 500
    const badBoard = await req(env, '/leaderboard/%ZZ');
    expect(badBoard.status).toBe(400);
    const badEntryUrl = await req(env, '/entries/%ZZ');
    expect(badEntryUrl.status).toBe(400);

    // 4. OTP replay with same code/challengeId is rejected
    const sendRes = await req(env, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'replay@example.com' }),
    });
    const v1 = await req(env, '/auth/verify-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'replay@example.com',
        code: sendRes.body.devCode,
        challengeId: sendRes.body.challengeId,
      }),
    });
    expect(v1.status).toBe(200);
    const v2 = await req(env, '/auth/verify-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'replay@example.com',
        code: sendRes.body.devCode,
        challengeId: sendRes.body.challengeId,
      }),
    });
    expect(v2.status).toBe(401);

    // 5. Resend 502 failure cleans up challenge so immediate retry is not rate-limited (429)
    const fetchMock = vi
      .spyOn(globalThis, 'fetch')
      .mockResolvedValueOnce(new Response('upstream error', { status: 500 }))
      .mockResolvedValueOnce(new Response(JSON.stringify({ id: 'ok_1' }), { status: 200 }));
    const { env: resendEnv } = createEnv({ RESEND_API_KEY: 're_test_key' });
    const failSend = await req(resendEnv, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'retry@example.com' }),
    });
    expect(failSend.status).toBe(502);

    const retrySend = await req(resendEnv, '/auth/send-code', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'retry@example.com' }),
    });
    expect(retrySend.status).toBe(200);
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });
});
