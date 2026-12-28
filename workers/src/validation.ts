import { deterministicPairId } from './crypto';
import { maskProfanity } from './profanity';
import { UserProfile } from './types';

export const VALID_COLLECTIONS = new Set([
  'posts',
  'comments',
  'likes',
  'rooms',
  'members',
  'messages',
  'scores',
  'reports',
  'audit_logs',
]);

export const MAX_SCORE_MINUTES = 7 * 24 * 60; // 10,080 minutes in 7 days
export const MAX_SCORE_HOURS = 10_000;
export const PROFILE_LOCK_DAYS = 30;
export const PROFILE_LOCK_MS = PROFILE_LOCK_DAYS * 24 * 60 * 60 * 1000;

export class ValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ValidationError';
  }
}

export function normalizeEmail(value: string): string {
  return value.trim().toLowerCase();
}

export function validEmail(value: string): boolean {
  return value.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
}

export function normalizeEmailCode(value: string): string {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  let out = value;
  for (let i = 0; i < 10; i++) {
    out = out.replaceAll(fa[i], String(i)).replaceAll(ar[i], String(i));
  }
  return out.replace(/\s+/g, '');
}

export function validateEntryPayloadSync(params: {
  collection: string;
  ownerId: string;
  body: string;
  parentId: string;
  title?: string;
}): { body: string; parentId: string; title: string } {
  const { collection, ownerId, body, parentId, title = '' } = params;
  if (!VALID_COLLECTIONS.has(collection)) {
    throw new ValidationError('Unknown collection');
  }
  if (!ownerId || ownerId.length > 64) {
    throw new ValidationError('Invalid ownerId');
  }
  if (parentId.length > 80) {
    throw new ValidationError('Invalid parentId');
  }

  const cleanBody = body.trim();
  const cleanParent = parentId.trim();
  const cleanTitle = maskProfanity(title.trim().slice(0, 200));

  if (collection === 'scores') {
    if (cleanBody.startsWith('{')) {
      let scoreObj: Record<string, unknown>;
      try {
        const parsed = JSON.parse(cleanBody);
        if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
          throw new ValidationError('Invalid score JSON');
        }
        scoreObj = parsed as Record<string, unknown>;
      } catch (err) {
        if (err instanceof ValidationError) throw err;
        throw new ValidationError('Invalid score JSON');
      }
      const boardId = String(scoreObj.boardId ?? '').trim();
      if (!boardId || boardId.length > 80) {
        throw new ValidationError('Invalid boardId');
      }
      const hours = scoreObj.hours;
      if (typeof hours !== 'number' || !Number.isInteger(hours)) {
        throw new ValidationError('Hours must be a whole integer');
      }
      if (hours < 0 || hours > MAX_SCORE_HOURS) {
        throw new ValidationError('Hours out of range');
      }
      const sanitized: Record<string, unknown> = {
        boardId,
        hours,
        avatar: String(scoreObj.avatar ?? '').slice(0, 24),
        grade: String(scoreObj.grade ?? '').slice(0, 24),
        track: maskProfanity(String(scoreObj.track ?? '').slice(0, 60)),
      };
      return {
        body: JSON.stringify(sanitized),
        parentId: boardId,
        title: cleanTitle,
      };
    }

    if (cleanParent !== '') {
      throw new ValidationError('Score parentId must be empty');
    }
    if (!/^\d{1,5}$/.test(cleanBody)) {
      throw new ValidationError('Score must be an integer');
    }
    const minutes = Number.parseInt(cleanBody, 10);
    if (minutes < 0 || minutes > MAX_SCORE_MINUTES) {
      throw new ValidationError('Score out of 7-day range');
    }
    return {
      body: String(minutes),
      parentId: '',
      title: cleanTitle,
    };
  }

  if (collection === 'likes') {
    if (!cleanParent) {
      throw new ValidationError('likes requires parentId');
    }
    if (cleanBody !== '') {
      throw new ValidationError('likes body must be empty');
    }
    return {
      body: '',
      parentId: cleanParent,
      title: cleanTitle,
    };
  }

  if (collection === 'members') {
    if (!cleanParent) {
      throw new ValidationError('members requires parentId');
    }
    return {
      body: maskProfanity(cleanBody.slice(0, 200)),
      parentId: cleanParent,
      title: cleanTitle,
    };
  }

  if (collection === 'rooms') {
    if (!cleanBody || cleanBody.length > 200) {
      throw new ValidationError('Room name must be 1..200 characters');
    }
    return {
      body: maskProfanity(cleanBody),
      parentId: cleanParent,
      title: cleanTitle,
    };
  }

  if ((collection === 'comments' || collection === 'messages') && !cleanParent) {
    throw new ValidationError(`${collection} requires parentId`);
  }

  if (!cleanBody || cleanBody.length > 2000) {
    throw new ValidationError('Body must be 1..2000 characters');
  }

  return {
    body: maskProfanity(cleanBody),
    parentId: cleanParent,
    title: cleanTitle,
  };
}

export async function resolveEntryId(params: {
  collection: string;
  ownerId: string;
  parentId: string;
  body: string;
  requestedId?: string;
}): Promise<string> {
  const { collection, ownerId, parentId, body, requestedId } = params;
  const cleanRequested = (requestedId ?? '').trim();

  if (collection === 'likes' || collection === 'members') {
    return deterministicPairId(ownerId, parentId.trim());
  }

  if (collection === 'scores') {
    if (
      cleanRequested &&
      /^[A-Za-z0-9._:-]{1,64}$/.test(cleanRequested) &&
      body.trim().startsWith('{')
    ) {
      return cleanRequested;
    }
    return ownerId;
  }

  if (cleanRequested) {
    if (!/^[A-Za-z0-9._:-]{1,64}$/.test(cleanRequested)) {
      throw new ValidationError('Invalid entry id');
    }
    return cleanRequested;
  }

  return crypto.randomUUID();
}

export function gradeHasNoTrack(grade: string): boolean {
  return grade === 'elementary';
}

export function validateAndMergeProfile(params: {
  existingProfile: UserProfile;
  existingName: string;
  patch: Record<string, unknown>;
  now?: Date;
}): {
  ok: true;
  name: string;
  profile: UserProfile;
} | {
  ok: false;
  status: number;
  error: string;
  remainingDays?: number;
} {
  const now = params.now ?? new Date();
  const prev = params.existingProfile;
  const patch = params.patch;

  const incomingName =
    typeof patch.name === 'string' ? maskProfanity(patch.name.trim()).slice(0, 60) : undefined;
  const nextName =
    incomingName !== undefined && incomingName.length > 0
      ? incomingName
      : maskProfanity(params.existingName.trim()) || 'همراه راهیار';

  const hasGradePatch = 'grade' in patch;
  const nextGradeVal = hasGradePatch ? String(patch.grade ?? '').trim().slice(0, 32) : (prev.grade ?? '');

  // Normalize track / subject (Flutter UserProfile uses `subject`; API also accepts `track`).
  // Grades without a study track always store an empty track.
  const hasTrackPatch = 'track' in patch || 'subject' in patch;
  const rawTrack =
    'track' in patch ? patch.track : 'subject' in patch ? patch.subject : undefined;
  const nextTrackVal = gradeHasNoTrack(nextGradeVal)
    ? ''
    : rawTrack === undefined
      ? (prev.track ?? prev.subject ?? '')
      : maskProfanity(String(rawTrack ?? '').trim()).slice(0, 60);

  const hasAgePatch = 'age' in patch;
  const nextAgeVal = hasAgePatch
    ? patch.age === null || patch.age === ''
      ? null
      : Number(patch.age)
    : (prev.age ?? null);

  if (nextAgeVal !== null && (!Number.isInteger(nextAgeVal) || nextAgeVal < 6 || nextAgeVal > 100)) {
    return { ok: false, status: 400, error: 'Age must be an integer between 6 and 100' };
  }

  const prevGender = prev.gender ?? '';
  const hasGenderPatch = 'gender' in patch;
  const nextGenderVal = hasGenderPatch
    ? String(patch.gender ?? '').trim().slice(0, 24)
    : prevGender;
  if (
    hasGenderPatch &&
    nextGenderVal !== '' &&
    !['female', 'male', 'unspecified'].includes(nextGenderVal)
  ) {
    return { ok: false, status: 400, error: 'Invalid gender' };
  }

  // Legacy empty/'unspecified' gender is not locked until a real gender ('male'/'female') is chosen.
  const genderWasUnset = prevGender === '' || prevGender === 'unspecified';
  const genderLockedChanged =
    hasGenderPatch && nextGenderVal !== prevGender && !genderWasUnset;
  const choseRealGender =
    hasGenderPatch &&
    genderWasUnset &&
    (nextGenderVal === 'male' || nextGenderVal === 'female');
  const trackLockedChanged =
    !gradeHasNoTrack(nextGradeVal) &&
    hasTrackPatch &&
    nextTrackVal !== (prev.track ?? prev.subject ?? '');

  // Check 30-day lock for age, grade, real gender, and track/subject
  const lockedChanged =
    (hasAgePatch && nextAgeVal !== (prev.age ?? null)) ||
    (hasGradePatch && nextGradeVal !== (prev.grade ?? '')) ||
    genderLockedChanged ||
    trackLockedChanged;

  let nextLockedUpdatedAt = prev.lockedFieldsUpdatedAt;
  if (lockedChanged) {
    if (prev.lockedFieldsUpdatedAt) {
      const prevTime = Date.parse(prev.lockedFieldsUpdatedAt);
      if (!Number.isNaN(prevTime)) {
        const elapsedMs = now.getTime() - prevTime;
        if (elapsedMs < PROFILE_LOCK_MS) {
          const elapsedDays = Math.floor(elapsedMs / (24 * 60 * 60 * 1000));
          const remainingDays = Math.max(1, PROFILE_LOCK_DAYS - elapsedDays);
          return {
            ok: false,
            status: 403,
            error: `Profile locked fields can only be updated once every ${PROFILE_LOCK_DAYS} days`,
            remainingDays,
          };
        }
      }
    }
    nextLockedUpdatedAt = now.toISOString();
  } else if (choseRealGender) {
    nextLockedUpdatedAt = now.toISOString();
  }

  const nextBio =
    'bio' in patch
      ? maskProfanity(String(patch.bio ?? '').trim()).slice(0, 300)
      : (prev.bio ?? '');

  const nextAvatar =
    'avatar' in patch ? String(patch.avatar ?? '').trim().slice(0, 32) : (prev.avatar ?? '');

  // Strip device-local photoPath so local filesystem paths never persist in D1.
  const merged: UserProfile = {
    name: nextName,
    age: nextAgeVal,
    grade: nextGradeVal,
    gender: nextGenderVal,
    avatar: nextAvatar,
    track: nextTrackVal,
    subject: nextTrackVal,
    bio: nextBio,
    ...(nextLockedUpdatedAt ? { lockedFieldsUpdatedAt: nextLockedUpdatedAt } : {}),
  };

  return { ok: true, name: nextName, profile: merged };
}
