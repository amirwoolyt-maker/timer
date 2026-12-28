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

    const listLikes = await req(env, `/entries/likes?parentId=${postId}`, {
      headers: { Authorization: `Bearer ${user1.token}` },
    });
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

    const postsAfter = await req(env, '/entries/posts', {
      headers: { Authorization: `Bearer ${u1.token}` },
    });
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

  it('supports Study Room members collection and zero-minute scores', async () => {
    const { env } = createEnv();
    const alice = await signInUser(env, 'alice.room@example.com');

    // Create a room
    const roomRes = await req(env, '/entries/rooms', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({ body: 'اتاق کنکور ریاضی' }),
    });
    expect(roomRes.status).toBe(201);
    const roomId = roomRes.body.id as string;

    // Join room via POST /entries/members with empty body (as CloudHubPage does)
    const joinRes = await req(env, '/entries/members', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({ body: '', parentId: roomId }),
    });
    expect(joinRes.status).toBe(201);

    // List members
    const listMembers = await req(env, `/entries/members?parentId=${roomId}`, {
      headers: { Authorization: `Bearer ${alice.token}` },
    });
    expect(listMembers.status).toBe(200);
    expect(listMembers.body.entries).toHaveLength(1);
    expect(listMembers.body.entries[0].ownerId).toBe(alice.user.id);

    // Leave room
    const leaveRes = await req(env, `/entries/members/${joinRes.body.id}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${alice.token}` },
    });
    expect(leaveRes.status).toBe(200);

    // Allow 0-minute legacy score without 400
    const zeroScore = await req(env, '/entries/scores', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({ body: '0', parentId: '' }),
    });
    expect(zeroScore.status).toBe(201);
    expect(zeroScore.body.entry.body).toBe('0');
  });

  it('supports D1 /sync GET and POST with last-write-wins, tombstones, and since filtering', async () => {
    const { env } = createEnv();
    const alice = await signInUser(env, 'alice.sync@example.com');
    const bob = await signInUser(env, 'bob.sync@example.com');

    // Unauthenticated sync is rejected
    const unauthGet = await req(env, '/sync');
    expect(unauthGet.status).toBe(401);
    const unauthPost = await req(env, '/sync', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ items: [] }),
    });
    expect(unauthPost.status).toBe(401);

    // Push initial items for Alice
    const t1 = '2026-12-26T10:00:00.000Z';
    const t2 = '2026-12-26T12:00:00.000Z';
    const tOlder = '2026-12-26T09:00:00.000Z';

    const push1 = await req(env, '/sync', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({
        items: [
          {
            entityType: 'tasks',
            entityId: 'task-1',
            payload: { title: 'Physics Ch.1', completed: false },
            updatedAt: t2,
          },
          {
            entityType: 'gamification',
            entityId: 'xp_pet',
            payload: { xp: 450, level: 2, petStage: 'sprout' },
            updatedAt: t1,
          },
        ],
      }),
    });
    expect(push1.status).toBe(200);
    expect(push1.body.accepted).toBe(2);

    // Older write must NOT overwrite newer t2 item (last-write-wins)
    const pushStale = await req(env, '/sync', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({
        items: [
          {
            entityType: 'tasks',
            entityId: 'task-1',
            payload: { title: 'Stale Title', completed: true },
            updatedAt: tOlder,
          },
        ],
      }),
    });
    expect(pushStale.status).toBe(200);

    const getAll = await req(env, '/sync', {
      headers: { Authorization: `Bearer ${alice.token}` },
    });
    expect(getAll.status).toBe(200);
    expect(getAll.body.items).toHaveLength(2);
    const taskItem = (getAll.body.items as Array<Record<string, any>>).find(
      (i) => i.entityId === 'task-1',
    );
    expect(taskItem?.payload.title).toBe('Physics Ch.1');
    expect(taskItem?.updatedAt).toBe(t2);

    // Incremental since=t1 returns only items strictly after t1 (i.e. task-1 at t2)
    const getSince = await req(env, `/sync?since=${encodeURIComponent(t1)}`, {
      headers: { Authorization: `Bearer ${alice.token}` },
    });
    expect(getSince.status).toBe(200);
    expect(getSince.body.items).toHaveLength(1);
    expect(getSince.body.items[0].entityId).toBe('task-1');

    // Tombstone deletion at t3 > t2
    const t3 = '2026-12-26T14:00:00.000Z';
    const pushDelete = await req(env, '/sync', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({
        items: [
          {
            entityType: 'tasks',
            entityId: 'task-1',
            payload: { title: 'Physics Ch.1', completed: false },
            updatedAt: t3,
            deletedAt: t3,
          },
        ],
      }),
    });
    expect(pushDelete.status).toBe(200);

    const getAfterDelete = await req(env, '/sync?entityType=tasks', {
      headers: { Authorization: `Bearer ${alice.token}` },
    });
    expect(getAfterDelete.status).toBe(200);
    expect(getAfterDelete.body.items).toHaveLength(1);
    expect(getAfterDelete.body.items[0].deletedAt).toBe(t3);

    // User isolation: Bob sees 0 items
    const bobSync = await req(env, '/sync', {
      headers: { Authorization: `Bearer ${bob.token}` },
    });
    expect(bobSync.status).toBe(200);
    expect(bobSync.body.items).toHaveLength(0);

    // Invalid entityType is rejected with 400
    const badSync = await req(env, '/sync', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${alice.token}`,
      },
      body: JSON.stringify({
        items: [
          {
            entityType: 'unknown_table',
            entityId: '1',
            payload: {},
            updatedAt: t3,
          },
        ],
      }),
    });
    expect(badSync.status).toBe(400);
  });

  it('supports email+password register, duplicate rejection, login, forgot-password, and reset-password', async () => {
    const { env } = createEnv();

    // Weak password rejected
    const weakRes = await req(env, '/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: '123',
        name: 'سارا',
      }),
    });
    expect(weakRes.status).toBe(400);

    // Valid register
    const regRes = await req(env, '/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: 'StrongPassword123',
        name: 'سارا',
      }),
    });
    expect(regRes.status).toBe(201);
    expect(regRes.body.token).toBeTruthy();
    expect(regRes.body.user.email).toBe('sara@example.com');
    expect(regRes.body.user.name).toBe('سارا');

    // Duplicate email rejected with 409
    const dupRes = await req(env, '/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: 'AnotherPassword123',
      }),
    });
    expect(dupRes.status).toBe(409);

    // Wrong password rejected with 401
    const badLogin = await req(env, '/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: 'WrongPassword',
      }),
    });
    expect(badLogin.status).toBe(401);

    // Correct login succeeds
    const loginRes = await req(env, '/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: 'StrongPassword123',
      }),
    });
    expect(loginRes.status).toBe(200);
    const oldToken = loginRes.body.token as string;

    // Forgot password issues devCode
    const forgotRes = await req(env, '/auth/forgot-password', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'sara@example.com' }),
    });
    expect(forgotRes.status).toBe(200);
    expect(forgotRes.body.devCode).toMatch(/^\d{6}$/);

    // Reset password updates hash and invalidates old session
    const resetRes = await req(env, '/auth/reset-password', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        code: forgotRes.body.devCode,
        newPassword: 'BrandNewPassword456',
      }),
    });
    expect(resetRes.status).toBe(200);
    const newToken = resetRes.body.token as string;
    expect(newToken).not.toBe(oldToken);

    // Old token invalidated
    const oldMe = await req(env, '/auth/me', {
      headers: { Authorization: `Bearer ${oldToken}` },
    });
    expect(oldMe.status).toBe(401);

    // Old password rejected, new password accepted
    const oldPwLogin = await req(env, '/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: 'StrongPassword123',
      }),
    });
    expect(oldPwLogin.status).toBe(401);

    const newPwLogin = await req(env, '/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'sara@example.com',
        password: 'BrandNewPassword456',
      }),
    });
    expect(newPwLogin.status).toBe(200);
  });

  it('enforces Phase 1 security, rate limits, profanity whitelist, leaderboard reset guard, and sync pagination', async () => {
    const { env, mockDb } = createEnv();

    // L-1: profanity whitelist preserves benign words/names
    expect(maskProfanity('skirt kirk shakir zakir bashir')).toBe(
      'skirt kirk shakir zakir bashir',
    );

    // H-5: strip client-supplied resetReason and resetAt from POST /entries/scores
    const cleanedScore = validateEntryPayloadSync({
      collection: 'scores',
      ownerId: 'u1',
      body: JSON.stringify({
        boardId: 'pomodoro',
        hours: 5,
        resetReason: 'fake reason',
        resetAt: '2026-01-01T00:00:00.000Z',
      }),
      parentId: '',
    });
    const parsedScore = JSON.parse(cleanedScore.body) as Record<string, unknown>;
    expect(parsedScore.resetReason).toBeUndefined();
    expect(parsedScore.resetAt).toBeUndefined();

    const user = await signInUser(env, 'phase1.user@example.com');
    const admin = await signInUser(env, 'phase1.admin@example.com');
    mockDb.db
      .prepare("UPDATE users SET role = 'admin' WHERE id = ?")
      .run(admin.user.id);

    // C-2: GET /entries/:collection requires auth (401)
    expect((await req(env, '/entries/posts')).status).toBe(401);
    expect((await req(env, '/entries/reports')).status).toBe(401);
    expect((await req(env, '/entries/audit_logs')).status).toBe(401);

    // C-2: social collection works when authenticated
    expect(
      (
        await req(env, '/entries/posts', {
          headers: { Authorization: `Bearer ${user.token}` },
        })
      ).status,
    ).toBe(200);

    // C-2: restricted collections return 403 for non-admin, 200 for admin / x-admin-secret
    expect(
      (
        await req(env, '/entries/reports', {
          headers: { Authorization: `Bearer ${user.token}` },
        })
      ).status,
    ).toBe(403);
    expect(
      (
        await req(env, '/entries/audit_logs', {
          headers: { Authorization: `Bearer ${user.token}` },
        })
      ).status,
    ).toBe(403);
    expect(
      (
        await req(env, '/entries/reports', {
          headers: { Authorization: `Bearer ${admin.token}` },
        })
      ).status,
    ).toBe(200);
    expect(
      (
        await req(env, '/entries/audit_logs', {
          headers: { 'x-admin-secret': 'super-secret-admin-key' },
        })
      ).status,
    ).toBe(200);

    // M-5: extraMeta whitelists keys and masks profanity
    const postWithMeta = await req(env, '/entries/posts', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        body: 'سلام',
        meta: {
          tag: 'study shit',
          evilField: 'should-be-dropped',
          name: 'Spoofed Name',
        },
      }),
    });
    expect(postWithMeta.status).toBe(201);
    expect(postWithMeta.body.entry.meta.tag).toBe('study ****');
    expect(postWithMeta.body.entry.meta.evilField).toBeUndefined();
    expect(postWithMeta.body.entry.meta.name).not.toBe('Spoofed Name');

    // H-5: reset user cannot immediately republish inflated score, but can publish 1 legitimate hour
    const pub100 = await req(env, '/leaderboard/publish', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ boardId: 'pomodoro', hours: 100 }),
    });
    expect(pub100.status).toBe(200);
    const resetRes = await req(env, '/admin/leaderboard/reset', {
      method: 'POST',
      headers: {
        'x-admin-secret': 'super-secret-admin-key',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        boardId: 'pomodoro',
        userId: user.user.id,
        reason: 'تقلب',
      }),
    });
    expect(resetRes.status).toBe(200);
    const republishInflated = await req(env, '/leaderboard/publish', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ boardId: 'pomodoro', hours: 100 }),
    });
    expect(republishInflated.status).toBe(403);
    const republishOneHour = await req(env, '/leaderboard/publish', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ boardId: 'pomodoro', hours: 1 }),
    });
    expect(republishOneHour.status).toBe(200);

    // H-3: /auth/login rate limit after 10 failures
    const regRl = await req(env, '/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'ratelimit@example.com',
        password: 'ValidPassword123',
        name: 'آرش',
      }),
    });
    expect(regRl.status).toBe(201);
    for (let i = 0; i < 10; i++) {
      const fail = await req(env, '/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email: 'ratelimit@example.com',
          password: 'WrongPassword',
        }),
      });
      expect(fail.status).toBe(401);
    }
    const blockedLogin = await req(env, '/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'ratelimit@example.com',
        password: 'ValidPassword123',
      }),
    });
    expect(blockedLogin.status).toBe(429);

    // H-3: /auth/forgot-password cooldown returns 429 and preserves reset_attempts
    const fp1 = await req(env, '/auth/forgot-password', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'ratelimit@example.com' }),
    });
    expect(fp1.status).toBe(200);
    // Simulate 2 failed attempts on reset code
    mockDb.db
      .prepare('UPDATE users SET reset_attempts = 2 WHERE email = ?')
      .run('ratelimit@example.com');
    const fp2 = await req(env, '/auth/forgot-password', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'ratelimit@example.com' }),
    });
    expect(fp2.status).toBe(429);
    const attemptRow = mockDb.db
      .prepare('SELECT reset_attempts FROM users WHERE email = ?')
      .get('ratelimit@example.com') as { reset_attempts: number };
    expect(attemptRow.reset_attempts).toBe(2);

    // H-3: Resend 5xx clears reset_code_hash on forgot-password
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(
      new Response('boom', { status: 500 }),
    );
    const { env: resendEnv, mockDb: resendDb } = createEnv({
      RESEND_API_KEY: 're_test_key',
    });
    await req(resendEnv, '/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'resendfail@example.com',
        password: 'ValidPassword123',
      }),
    });
    const fpFail = await req(resendEnv, '/auth/forgot-password', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'resendfail@example.com' }),
    });
    expect(fpFail.status).toBe(502);
    const clearedRow = resendDb.db
      .prepare('SELECT reset_code_hash FROM users WHERE email = ?')
      .get('resendfail@example.com') as { reset_code_hash: string | null };
    expect(clearedRow.reset_code_hash).toBeNull();

    // H-4, M-7, H-6: /sync pagination, future updatedAt clamping, and new entity types
    const futureTs = new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString();
    const syncItems = [
      { entityType: 'alarms', entityId: 'a1', payload: { label: 'Morning' }, updatedAt: '2026-12-26T10:00:00.000Z' },
      { entityType: 'books', entityId: 'b1', payload: { title: 'Physics' }, updatedAt: '2026-12-26T10:01:00.000Z' },
      { entityType: 'task_configs', entityId: 'taskConfig:t1', payload: { raw: '{}' }, updatedAt: '2026-12-26T10:02:00.000Z' },
      { entityType: 'project_metas', entityId: 'project.meta:p1', payload: { raw: '{}' }, updatedAt: '2026-12-26T10:03:00.000Z' },
      { entityType: 'note_metas', entityId: 'note.meta:n1', payload: { raw: '{}' }, updatedAt: futureTs },
    ];
    const postSync = await req(env, '/sync', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ items: syncItems }),
    });
    expect(postSync.status).toBe(200);
    expect(postSync.body.accepted).toBe(5);

    const page1 = await req(env, '/sync?limit=2&offset=0', {
      headers: { Authorization: `Bearer ${user.token}` },
    });
    expect(page1.status).toBe(200);
    expect(page1.body.items).toHaveLength(2);
    expect(page1.body.hasMore).toBe(true);
    expect(page1.body.nextOffset).toBe(2);

    const page2 = await req(env, '/sync?limit=2&offset=2', {
      headers: { Authorization: `Bearer ${user.token}` },
    });
    expect(page2.status).toBe(200);
    expect(page2.body.items).toHaveLength(2);
    expect(page2.body.hasMore).toBe(true);
    expect(page2.body.nextOffset).toBe(4);

    const page3 = await req(env, '/sync?limit=2&offset=4', {
      headers: { Authorization: `Bearer ${user.token}` },
    });
    expect(page3.status).toBe(200);
    expect(page3.body.items).toHaveLength(1);
    expect(page3.body.hasMore).toBe(false);
    expect(page3.body.nextOffset).toBeNull();
    // Future updatedAt must have been clamped close to server clock
    const clampedMs = Date.parse(page3.body.items[0].updatedAt);
    expect(clampedMs).toBeLessThan(Date.now() + 60_000);
  });

  it('validates /sync payload UTF-8 bytes, strips photoPath, handles gradeHasNoTrack, and unlocks legacy unspecified gender', async () => {
    const { env } = createEnv();
    const user = await signInUser(env, 'round1.worker@example.com');
    const ts = '2026-12-27T10:00:00.000Z';

    // 20,000 Persian chars are 20,000 UTF-16 code units (< 32,768) but 40,000 UTF-8 bytes (> 32,768)
    const bigPersian = await req(env, '/sync', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        items: [
          {
            entityType: 'notes',
            entityId: 'n-big',
            payload: { body: 'س'.repeat(20_000) },
            updatedAt: ts,
          },
        ],
      }),
    });
    expect(bigPersian.status).toBe(400);
    expect(String(bigPersian.body.error)).toContain('too large');

    // Within UTF-8 limit succeeds
    const okUtf8 = await req(env, '/sync', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${user.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        items: [
          {
            entityType: 'notes',
            entityId: 'n-ok',
            payload: { body: 'س'.repeat(10_000) },
            updatedAt: ts,
          },
        ],
      }),
    });
    expect(okUtf8.status).toBe(200);

    // Strips device-local photoPath from incoming patch and legacy existing profile
    const t0 = new Date('2026-12-01T00:00:00.000Z');
    const stripped = validateAndMergeProfile({
      existingProfile: {
        name: 'سارا',
        age: 17,
        grade: '12',
        gender: 'unspecified',
        track: 'علوم تجربی',
        photoPath: '/data/user/0/old/avatar.png',
        lockedFieldsUpdatedAt: t0.toISOString(),
      },
      existingName: 'سارا',
      patch: {
        photoPath: '/data/user/0/new/avatar.png',
        bio: 'آماده کنکور',
      },
      now: new Date('2026-12-03T00:00:00.000Z'),
    });
    expect(stripped.ok).toBe(true);
    if (!stripped.ok) return;
    expect(stripped.profile.photoPath).toBeUndefined();

    // Legacy photoPath already persisted in D1 must not leak via GET /auth/me
    await env.DB.prepare('UPDATE users SET profile_json = ? WHERE id = ?')
      .bind(
        JSON.stringify({
          name: 'Legacy',
          age: 17,
          grade: '12',
          gender: 'female',
          avatar: 'fox',
          track: 'ریاضی و فیزیک',
          photoPath: '/data/user/0/legacy/avatar.png',
        }),
        user.user.id,
      )
      .run();
    const meRes = await req(env, '/auth/me', {
      method: 'GET',
      headers: { Authorization: `Bearer ${user.token}` },
    });
    expect(meRes.status).toBe(200);
    expect((meRes.body.user as { profile: Record<string, unknown> }).profile.photoPath).toBeUndefined();

    // Legacy 'unspecified' gender can be set to a real gender even inside 30-day lock window
    const t2 = new Date('2026-12-03T00:00:00.000Z');
    const unlockGender = validateAndMergeProfile({
      existingProfile: stripped.profile,
      existingName: stripped.name,
      patch: { gender: 'female' },
      now: t2,
    });
    expect(unlockGender.ok).toBe(true);
    if (!unlockGender.ok) return;
    expect(unlockGender.profile.gender).toBe('female');
    expect(unlockGender.profile.lockedFieldsUpdatedAt).toBe(t2.toISOString());

    // Once real gender is chosen, changing it again within 30 days is blocked
    const relockedGender = validateAndMergeProfile({
      existingProfile: unlockGender.profile,
      existingName: unlockGender.name,
      patch: { gender: 'male' },
      now: new Date('2026-12-05T00:00:00.000Z'),
    });
    expect(relockedGender.ok).toBe(false);
    if (!relockedGender.ok) {
      expect(relockedGender.status).toBe(403);
    }

    // Elementary grade clears track/subject and ignores track patch without triggering lock
    const elemProfile = validateAndMergeProfile({
      existingProfile: {},
      existingName: 'امیر',
      patch: { age: 10, grade: 'elementary', gender: 'male', track: 'ریاضی' },
      now: t0,
    });
    expect(elemProfile.ok).toBe(true);
    if (!elemProfile.ok) return;
    expect(elemProfile.profile.track).toBe('');
    expect(elemProfile.profile.subject).toBe('');

    const elemTrackIgnore = validateAndMergeProfile({
      existingProfile: elemProfile.profile,
      existingName: elemProfile.name,
      patch: { subject: 'تجربی' },
      now: t2,
    });
    expect(elemTrackIgnore.ok).toBe(true);
    if (!elemTrackIgnore.ok) return;
    expect(elemTrackIgnore.profile.track).toBe('');
    expect(elemTrackIgnore.profile.subject).toBe('');
  });
});
