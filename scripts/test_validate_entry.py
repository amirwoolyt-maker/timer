import json
from pathlib import Path
import sys
import unittest

FUNCTION_SRC = Path(__file__).resolve().parents[1] / "functions" / "validate_entry" / "src"
sys.path.insert(0, str(FUNCTION_SRC))

from main import (  # noqa: E402
    ValidationError,
    deterministic_pair_id,
    extract_owner_from_permissions,
    handle_event,
    handle_http,
    mask_profanity,
    validate_entry_payload,
)


class _FakeReq:
    def __init__(self, headers=None, body=None):
        self.headers = headers or {}
        self.body = body


class _FakeContext:
    def __init__(self, headers=None, body=None):
        self.req = _FakeReq(headers, body)


class _FakeServerClient:
    def __init__(self, real_name="سارا", rows=None):
        self.real_name = real_name
        self.rows = rows or {}
        self.deleted = []
        self.updated = []
        self.upserted = []

    def get_row(self, database_id, table_id, row_id):
        return self.rows.get((database_id, table_id, row_id))

    def get_user_display_name(self, user_id):
        return self.real_name

    def delete_row(self, database_id, table_id, row_id):
        self.deleted.append((database_id, table_id, row_id))

    def update_row(self, database_id, table_id, row_id, data):
        self.updated.append((database_id, table_id, row_id, data))
        return data

    def upsert_row(self, database_id, table_id, row_id, data, owner_id):
        self.upserted.append((database_id, table_id, row_id, data, owner_id))
        return data


class ValidateEntryTest(unittest.TestCase):
    def test_rejects_forged_owner_and_deletes_row(self):
        client = _FakeServerClient()
        ctx = _FakeContext(
            headers={"x-appwrite-event": "databases.rahyar.tables.posts.rows.r1.create"},
            body=json.dumps({
                "$id": "r1",
                "$permissions": ['read("users")', 'update("user:attacker")', 'delete("user:attacker")'],
                "data": {"ownerId": "victim", "name": "Victim", "body": "hello", "parentId": ""},
            }),
        )
        res = handle_event(ctx, client, "rahyar")
        self.assertFalse(res["ok"])
        self.assertEqual(res["reason"], "owner_mismatch")
        self.assertEqual(client.deleted, [("rahyar", "posts", "r1")])

    def test_sanitizes_spoofed_display_name(self):
        client = _FakeServerClient(real_name="سارا")
        ctx = _FakeContext(
            headers={"x-appwrite-event": "databases.rahyar.tables.posts.rows.r2.create"},
            body=json.dumps({
                "$id": "r2",
                "$permissions": ['read("users")', 'update("user:u1")', 'delete("user:u1")'],
                "data": {"ownerId": "u1", "name": "Admin", "body": "سلام", "parentId": ""},
            }),
        )
        res = handle_event(ctx, client, "rahyar")
        self.assertTrue(res["ok"])
        self.assertEqual(res["action"], "sanitized")
        self.assertEqual(client.updated[0][3]["name"], "سارا")

    def test_scores_enforce_owner_id_and_7_day_cap(self):
        client = _FakeServerClient()
        with self.assertRaises(ValidationError):
            validate_entry_payload("scores", row_id="other", owner_id="u1", body="120", parent_id="")
        with self.assertRaises(ValidationError):
            validate_entry_payload("scores", row_id="u1", owner_id="u1", body="99999", parent_id="")
        body, parent = validate_entry_payload("scores", row_id="u1", owner_id="u1", body=" 450 ", parent_id="")
        self.assertEqual((body, parent), ("450", ""))

        ctx = _FakeContext(
            headers={"x-appwrite-event": "databases.rahyar.tables.scores.rows.victim.create"},
            body=json.dumps({
                "$id": "victim",
                "$permissions": ['read("users")', 'update("user:attacker")', 'delete("user:attacker")'],
                "data": {"ownerId": "attacker", "name": "x", "body": "100", "parentId": ""},
            }),
        )
        res = handle_event(ctx, client, "rahyar")
        self.assertEqual(client.deleted, [("rahyar", "scores", "victim")])
        self.assertFalse(res["ok"])

    def test_likes_enforce_deterministic_id_and_http_mode_derives_identity(self):
        pair_id = deterministic_pair_id("u1", "post1")
        body, parent = validate_entry_payload("likes", row_id=pair_id, owner_id="u1", body="", parent_id="post1")
        self.assertEqual((body, parent), ("", "post1"))
        with self.assertRaises(ValidationError):
            validate_entry_payload("likes", row_id="wrong", owner_id="u1", body="", parent_id="post1")

        client = _FakeServerClient(real_name="علی")
        ctx = _FakeContext(
            headers={"x-appwrite-user-id": "u1"},
            body=json.dumps({"collection": "likes", "parentId": "post1", "body": ""}),
        )
        res, status = handle_http(ctx, client, "rahyar")
        self.assertEqual(status, 200)
        self.assertEqual(res["id"], pair_id)
        self.assertEqual(client.upserted[0][3]["ownerId"], "u1")
        self.assertEqual(client.upserted[0][3]["name"], "علی")

    def test_extract_owner_rejects_broad_permissions(self):
        self.assertIsNone(extract_owner_from_permissions(['update("any")', 'delete("user:u1")']))
        self.assertEqual(
            extract_owner_from_permissions(['read("users")', 'update("user:u1")', 'delete("user:u1")']),
            "u1",
        )

    def test_http_mode_blocks_idor_overwrite_of_other_users_post(self):
        client = _FakeServerClient(
            real_name="Attacker",
            rows={
                ("rahyar", "posts", "victim-post"): {
                    "$id": "victim-post",
                    "$permissions": ['read("users")', 'update("user:victim")', 'delete("user:victim")'],
                    "data": {"ownerId": "victim", "name": "Victim", "body": "original", "parentId": ""},
                }
            },
        )
        ctx = _FakeContext(
            headers={"X-Appwrite-User-Id": "attacker"},
            body=json.dumps({"collection": "posts", "id": "victim-post", "body": "hijacked"}),
        )
        res, status = handle_http(ctx, client, "rahyar")
        self.assertEqual(status, 403)
        self.assertFalse(res["ok"])
        self.assertEqual(client.upserted, [])

    def test_http_mode_allows_owner_to_update_own_post(self):
        client = _FakeServerClient(
            real_name="Victim",
            rows={
                ("rahyar", "posts", "own-post"): {
                    "$id": "own-post",
                    "$permissions": ['read("users")', 'update("user:victim")', 'delete("user:victim")'],
                    "data": {"ownerId": "victim", "name": "Victim", "body": "v1", "parentId": ""},
                }
            },
        )
        ctx = _FakeContext(
            headers={"X-Appwrite-User-Id": "victim"},
            body=json.dumps({"collection": "posts", "id": "own-post", "body": "v2"}),
        )
        res, status = handle_http(ctx, client, "rahyar")
        self.assertEqual(status, 200)
        self.assertTrue(res["ok"])
        self.assertEqual(client.upserted[0][2], "own-post")

    def test_mask_profanity_catches_obfuscation_and_keeps_safe_words(self):
        self.assertIn("*", mask_profanity("ک و ن"))
        self.assertIn("*", mask_profanity("𝐟𝐮𝐜𝐤"))
        self.assertIn("*", mask_profanity("fuuuuck"))
        self.assertEqual(mask_profanity("امیرعلی رضایی"), "امیرعلی رضایی")
        self.assertEqual(mask_profanity("پزشکی و کنکور"), "پزشکی و کنکور")

    def test_structured_whole_hour_scores_and_admin_reset(self):
        import os
        body, parent = validate_entry_payload(
            "scores",
            row_id="u1_123",
            owner_id="u1",
            body=json.dumps({"boardId": "pomodoro", "hours": 10, "track": "علوم تجربی"}),
            parent_id="pomodoro",
        )
        self.assertEqual(parent, "pomodoro")
        self.assertEqual(json.loads(body)["hours"], 10)
        with self.assertRaises(ValidationError):
            validate_entry_payload(
                "scores",
                row_id="u1_123",
                owner_id="u1",
                body=json.dumps({"boardId": "pomodoro", "hours": 10.5}),
                parent_id="pomodoro",
            )

        client = _FakeServerClient(real_name="کاربر ۱")
        os.environ["ADMIN_RESET_TOKEN"] = "secret-admin-test"
        try:
            denied_ctx = _FakeContext(
                headers={"x-appwrite-user-id": "u1"},
                body=json.dumps({"action": "reset_score", "targetUserId": "u2", "boardId": "pomodoro", "reason": "cheat"}),
            )
            _, denied_status = handle_http(denied_ctx, client, "rahyar")
            self.assertEqual(denied_status, 403)

            ok_ctx = _FakeContext(
                headers={"x-appwrite-user-id": "admin", "x-rahyar-admin-token": "secret-admin-test"},
                body=json.dumps({"action": "reset_score", "targetUserId": "u2", "boardId": "pomodoro", "reason": "تقلب زمانی"}),
            )
            res, ok_status = handle_http(ok_ctx, client, "rahyar")
            self.assertEqual(ok_status, 200)
            self.assertTrue(res["reset"])
            saved_body = json.loads(client.upserted[0][3]["body"])
            self.assertEqual(saved_body["hours"], 0)
            self.assertEqual(saved_body["resetReason"], "تقلب زمانی")
        finally:
            os.environ.pop("ADMIN_RESET_TOKEN", None)


if __name__ == "__main__":
    unittest.main()
