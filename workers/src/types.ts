export interface Env {
  DB: D1Database;
  RESEND_API_KEY?: string;
  RESEND_FROM_EMAIL?: string;
  DEV_OTP_ECHO?: string;
  ADMIN_SECRET?: string;
  OTP_PEPPER?: string;
  CORS_ORIGIN?: string;
}

export interface UserProfile {
  name?: string;
  age?: number | null;
  grade?: string;
  gender?: string;
  avatar?: string;
  track?: string;
  subject?: string;
  bio?: string;
  photoPath?: string;
  lockedFieldsUpdatedAt?: string;
}

export interface UserRow {
  id: string;
  email: string;
  name: string;
  role: string;
  profile_json: string;
  created_at: string;
  updated_at: string;
  password_hash?: string | null;
  password_salt?: string | null;
  email_verified?: number;
  reset_code_hash?: string | null;
  reset_expires_at?: number | null;
  reset_attempts?: number;
}

export interface PublicUser {
  id: string;
  email: string;
  name: string;
  role: string;
  profile: UserProfile;
  createdAt: string;
  updatedAt: string;
}

export interface OtpChallengeRow {
  id: string;
  email: string;
  code_hash: string;
  expires_at: number;
  attempts: number;
  created_at: number;
}

export interface SessionRow {
  token_hash: string;
  user_id: string;
  expires_at: number;
  created_at: number;
}

export interface EntryRow {
  id: string;
  collection: string;
  owner_id: string;
  title: string;
  body: string;
  meta_json: string;
  created_at: string;
  updated_at: string;
}

export interface PublicEntry {
  id: string;
  collection: string;
  ownerId: string;
  name: string;
  title: string;
  body: string;
  parentId: string;
  meta: Record<string, unknown>;
  createdAt: string;
  updatedAt: string;
}

export interface LeaderboardScoreRow {
  board_id: string;
  user_id: string;
  user_name: string;
  hours: number;
  updated_at: string;
}

export interface LeaderboardResetRow {
  id: string;
  board_id: string;
  user_id: string;
  reason: string;
  reset_by: string;
  created_at: string;
}
