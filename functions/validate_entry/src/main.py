"""Appwrite Function for server-side validation of Rahyar shared entries.

Supports two invocation modes:
1. Database row event triggers (`databases.*.tables.*.rows.*.create` / `*.update`):
   Audits the created/updated row, verifies ownerId against row permissions,
   verifies display name against the Appwrite Users record, enforces deterministic
   row IDs for `scores`, `likes`, and `members`, and deletes/fixes forged rows.
2. Authenticated HTTP execution (`x-appwrite-user-id` header):
   Creates/updates validated rows server-side without trusting client ownerId/name.
"""
import json
import os
import re
import urllib.error
import urllib.request
import uuid

VALID_COLLECTIONS = frozenset(
    {"posts", "comments", "likes", "messages", "rooms", "members", "scores"}
)
MAX_SCORE_MINUTES = 7 * 24 * 60  # 10,080 minutes in 7 days
MAX_SCORE_HOURS = 10000
USER_PERMISSION_RE = re.compile(r'^(?:update|delete)\("user:([^"]+)"\)$')

_BAD_WORDS = (
    "کیر", "کون", "کونی", "کسکش", "کصکش", "کص", "جنده", "قحبه",
    "مادرجنده", "مادرقحبه", "پدرسگ", "حرومزاده", "حرامزاده", "بیناموس",
    "بیشرف", "بیشعور", "دیوث", "گایید", "میگام", "بگا", "شاش", "ریدن",
    "گوز", "آشغال", "اشغال", "عوضی", "لاشی", "پفیوز", "جقی", "جق",
    "سکس", "پورن", "انتر", "عنتر",
    "fuck", "shit", "bitch", "bastard", "asshole", "dick", "pussy",
    "whore", "slut", "cunt", "nigger", "nigga", "faggot", "porn",
    "koni", "koon", "koskesh", "kir", "jende", "haroomzade", "dayoos",
)
_SAFE_WORDS = frozenset({
    "کنکور", "کلاس", "کوشش", "کوه", "کودک", "کسری", "کسب", "کسی",
    "کامپیوتر", "شکر", "شیر", "سیر", "دکتر", "مهندس", "پزشکی",
    "class", "classic", "pass", "grass", "glass", "mass", "analytics",
})


def _fold_text(raw: str) -> str:
    import unicodedata
    normalized = unicodedata.normalize("NFKC", raw).lower()
    out = []
    for ch in normalized:
        cp = ord(ch)
        if cp in (0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0xFEFF, 0x0640, 0x00AD):
            continue
        if 0x064B <= cp <= 0x065F or cp == 0x0670:
            continue
        ch = {
            "ي": "ی", "ى": "ی", "ئ": "ی", "ك": "ک", "ڪ": "ک",
            "آ": "ا", "أ": "ا", "إ": "ا", "ة": "ه", "ؤ": "و",
            "0": "o", "1": "i", "3": "e", "4": "a", "@": "a",
            "5": "s", "$": "s", "7": "t",
        }.get(ch, ch)
        if ch.isalpha():
            if not out or out[-1] != ch:
                out.append(ch)
    return "".join(out)


def mask_profanity(text: str) -> str:
    if not text or not text.strip():
        return text
    tokens = text.split()
    masked = []
    for tok in tokens:
        folded = _fold_text(tok)
        if folded in _SAFE_WORDS:
            masked.append(tok)
            continue
        if any(_fold_text(b) in folded for b in _BAD_WORDS):
            masked.append("*" * max(3, min(12, len(tok))))
        else:
            masked.append(tok)
    joined_candidate = _fold_text("".join(tokens))
    if (
        len(tokens) > 1
        and all(len(_fold_text(t)) <= 2 for t in tokens)
        and joined_candidate not in _SAFE_WORDS
        and any(_fold_text(b) in joined_candidate for b in _BAD_WORDS)
    ):
        return "*" * max(3, min(8, len(joined_candidate)))
    return " ".join(masked)


class ValidationError(ValueError):
    pass


def deterministic_pair_id(owner_id: str, parent_id: str) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_OID, f"{owner_id}:{parent_id}"))


def extract_owner_from_permissions(permissions: list[str]) -> str | None:
    update_owners = set()
    delete_owners = set()
    for perm in permissions or []:
        if perm.startswith('update("user:') and perm.endswith('")'):
            update_owners.add(perm[len('update("user:') : -2])
        elif perm.startswith('delete("user:') and perm.endswith('")'):
            delete_owners.add(perm[len('delete("user:') : -2])
        elif perm.startswith('write(') or perm.startswith('update("any")') or perm.startswith('delete("any")'):
            return None
    if len(update_owners) == 1 and update_owners == delete_owners:
        return next(iter(update_owners))
    return None


def validate_entry_payload(
    collection: str,
    *,
    row_id: str,
    owner_id: str,
    body: str,
    parent_id: str,
) -> tuple[str, str]:
    if collection not in VALID_COLLECTIONS:
        raise ValidationError("Unknown collection")
    if not owner_id or len(owner_id) > 36:
        raise ValidationError("Invalid ownerId")
    if len(parent_id) > 36:
        raise ValidationError("Invalid parentId")

    clean_body = body.strip()
    clean_parent = parent_id.strip()

    if collection == "scores":
        if clean_body.startswith("{"):
            try:
                score_obj = json.loads(clean_body)
            except ValueError as exc:
                raise ValidationError("Invalid score JSON") from exc
            board_id = str(score_obj.get("boardId", "")).strip()
            if not board_id or len(board_id) > 80:
                raise ValidationError("Invalid boardId")
            hours = score_obj.get("hours")
            if not isinstance(hours, int) or isinstance(hours, bool):
                raise ValidationError("Hours must be a whole integer")
            if hours < 0 or hours > MAX_SCORE_HOURS:
                raise ValidationError("Hours out of range")
            sanitized = {
                "boardId": board_id,
                "hours": hours,
                "avatar": str(score_obj.get("avatar", ""))[:24],
                "grade": str(score_obj.get("grade", ""))[:24],
                "track": mask_profanity(str(score_obj.get("track", ""))[:60]),
            }
            if score_obj.get("resetReason"):
                sanitized["resetReason"] = str(score_obj["resetReason"])[:240]
            if score_obj.get("resetAt"):
                sanitized["resetAt"] = str(score_obj["resetAt"])[:40]
            return json.dumps(sanitized, ensure_ascii=False), board_id
        if row_id != owner_id:
            raise ValidationError("Score row ID must equal ownerId")
        if clean_parent != "":
            raise ValidationError("Score parentId must be empty")
        if not re.fullmatch(r"\d{1,5}", clean_body):
            raise ValidationError("Score must be an integer")
        minutes = int(clean_body)
        if minutes < 0 or minutes > MAX_SCORE_MINUTES:
            raise ValidationError("Score out of 7-day range")
        return str(minutes), ""

    if collection in ("likes", "members"):
        if not clean_parent:
            raise ValidationError(f"{collection} requires parentId")
        expected_id = deterministic_pair_id(owner_id, clean_parent)
        if row_id != expected_id:
            raise ValidationError(f"{collection} row ID mismatch")
        if clean_body != "":
            raise ValidationError(f"{collection} body must be empty")
        return "", clean_parent

    if collection == "rooms":
        if not clean_body or len(clean_body) > 200:
            raise ValidationError("Room name must be 1..200 characters")
        return clean_body, clean_parent

    if collection in ("comments", "messages") and not clean_parent:
        raise ValidationError(f"{collection} requires parentId")

    if not clean_body or len(clean_body) > 2000:
        raise ValidationError("Body must be 1..2000 characters")

    return clean_body, clean_parent


class ServerClient:
    def __init__(self, endpoint: str, project_id: str, api_key: str):
        self.endpoint = endpoint.rstrip("/")
        self.project_id = project_id
        self.api_key = api_key

    def call(self, method: str, path: str, data: dict | None = None) -> dict:
        payload = None if data is None else json.dumps(data).encode("utf-8")
        req = urllib.request.Request(
            self.endpoint + path,
            data=payload,
            method=method,
            headers={
                "Content-Type": "application/json",
                "X-Appwrite-Project": self.project_id,
                "X-Appwrite-Key": self.api_key,
            },
        )
        with urllib.request.urlopen(req, timeout=15) as resp:
            raw = resp.read()
            return json.loads(raw) if raw else {}

    def get_row(self, database_id: str, table_id: str, row_id: str) -> dict | None:
        try:
            return self.call(
                "GET",
                f"/tablesdb/{database_id}/tables/{table_id}/rows/{row_id}",
            )
        except urllib.error.HTTPError as err:
            if err.code == 404:
                return None
            raise

    def get_user_display_name(self, user_id: str) -> str:
        user = self.call("GET", f"/users/{user_id}")
        name = str(user.get("name", "")).strip()
        return name[:100] if name else "همراه راهیار"

    def delete_row(self, database_id: str, table_id: str, row_id: str) -> None:
        self.call(
            "DELETE",
            f"/tablesdb/{database_id}/tables/{table_id}/rows/{row_id}",
        )

    def update_row(
        self, database_id: str, table_id: str, row_id: str, data: dict
    ) -> dict:
        return self.call(
            "PATCH",
            f"/tablesdb/{database_id}/tables/{table_id}/rows/{row_id}",
            {"data": data},
        )

    def upsert_row(
        self,
        database_id: str,
        table_id: str,
        row_id: str,
        data: dict,
        owner_id: str,
    ) -> dict:
        permissions = [
            'read("users")',
            f'update("user:{owner_id}")',
            f'delete("user:{owner_id}")',
        ]
        try:
            return self.call(
                "PATCH",
                f"/tablesdb/{database_id}/tables/{table_id}/rows/{row_id}",
                {"data": data, "permissions": permissions},
            )
        except urllib.error.HTTPError as err:
            if err.code != 404:
                raise
            return self.call(
                "POST",
                f"/tablesdb/{database_id}/tables/{table_id}/rows",
                {"rowId": row_id, "data": data, "permissions": permissions},
            )


def _collection_from_event(event: str) -> str | None:
    parts = event.split(".")
    # databases.<db>.tables.<table>.rows.<id>.(create|update)
    if len(parts) >= 6 and parts[2] in ("tables", "collections") and parts[4] in ("rows", "documents"):
        return parts[3]
    return None


def _normalized_headers(context) -> dict[str, str]:
    raw = getattr(context.req, "headers", {}) or {}
    return {str(k).lower(): str(v) for k, v in raw.items()}


def handle_event(context, client: ServerClient, database_id: str) -> dict:
    headers = _normalized_headers(context)
    event = headers.get("x-appwrite-event", "")
    collection = _collection_from_event(event)
    if collection not in VALID_COLLECTIONS:
        return {"ok": True, "ignored": True}

    raw_body = getattr(context.req, "body", None)
    row = json.loads(raw_body) if isinstance(raw_body, str) else (raw_body or {})
    row_id = str(row.get("$id", ""))
    data = row.get("data") if isinstance(row.get("data"), dict) else row
    owner_id = str(data.get("ownerId", ""))
    parent_id = str(data.get("parentId", ""))
    body = str(data.get("body", ""))
    name = str(data.get("name", ""))
    permissions = list(row.get("$permissions", []))

    perm_owner = extract_owner_from_permissions(permissions)
    header_uid = str(headers.get("x-appwrite-user-id", "")).strip()
    if perm_owner is None or owner_id != perm_owner or (header_uid and header_uid != owner_id):
        client.delete_row(database_id, collection, row_id)
        return {"ok": False, "action": "deleted", "reason": "owner_mismatch"}

    try:
        clean_body, clean_parent = validate_entry_payload(
            collection,
            row_id=row_id,
            owner_id=owner_id,
            body=body,
            parent_id=parent_id,
        )
    except ValidationError as exc:
        client.delete_row(database_id, collection, row_id)
        return {"ok": False, "action": "deleted", "reason": str(exc)}

    real_name = client.get_user_display_name(owner_id)
    if name != real_name or body != clean_body or parent_id != clean_parent:
        client.update_row(
            database_id,
            collection,
            row_id,
            {
                "ownerId": owner_id,
                "name": real_name,
                "body": clean_body,
                "parentId": clean_parent,
            },
        )
        return {"ok": True, "action": "sanitized"}

    return {"ok": True, "action": "accepted"}


def handle_http(context, client: ServerClient, database_id: str) -> tuple[dict, int]:
    headers = _normalized_headers(context)
    user_id = headers.get("x-appwrite-user-id", "").strip()
    if not user_id:
        return {"ok": False, "error": "Authentication required"}, 401

    raw_body = getattr(context.req, "body", None)
    payload = json.loads(raw_body) if isinstance(raw_body, str) else (raw_body or {})

    # Admin cheat-reset action with mandatory reason (requires ADMIN_RESET_TOKEN).
    if payload.get("action") == "reset_score":
        admin_token = os.environ.get("ADMIN_RESET_TOKEN", "")
        supplied_token = headers.get("x-rahyar-admin-token", "")
        if not admin_token or supplied_token != admin_token:
            return {"ok": False, "error": "Admin token required"}, 403
        target_user_id = str(payload.get("targetUserId", "")).strip()
        board_id = str(payload.get("boardId", "pomodoro")).strip()
        reason = str(payload.get("reason", "")).strip()
        if not target_user_id or not reason:
            return {"ok": False, "error": "targetUserId and reason are required"}, 400
        import datetime
        reset_payload = json.dumps(
            {
                "boardId": board_id,
                "hours": 0,
                "resetReason": reason[:240],
                "resetAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            },
            ensure_ascii=False,
        )
        row_id = f"{target_user_id}_{abs(hash(board_id))}"[:36]
        client.upsert_row(
            database_id,
            "scores",
            row_id,
            {
                "ownerId": target_user_id,
                "name": mask_profanity(client.get_user_display_name(target_user_id)),
                "body": reset_payload,
                "parentId": board_id,
            },
            target_user_id,
        )
        return {"ok": True, "reset": True, "reason": reason[:240]}, 200

    collection = str(payload.get("collection", ""))
    body = str(payload.get("body", ""))
    parent_id = str(payload.get("parentId", ""))

    requested_id = str(payload.get("id") or "").strip()
    if collection == "scores":
        row_id = requested_id if (requested_id and re.fullmatch(r"[A-Za-z0-9._-]{1,36}", requested_id) and body.strip().startswith("{")) else user_id
    elif collection in ("likes", "members"):
        row_id = deterministic_pair_id(user_id, parent_id.strip())
    elif requested_id:
        if not re.fullmatch(r"[A-Za-z0-9._-]{1,36}", requested_id):
            return {"ok": False, "error": "Invalid row id"}, 400
        if collection not in VALID_COLLECTIONS:
            return {"ok": False, "error": "Unknown collection"}, 400
        existing = client.get_row(database_id, collection, requested_id)
        if existing is not None:
            existing_data = (
                existing.get("data")
                if isinstance(existing.get("data"), dict)
                else existing
            )
            existing_owner = str(existing_data.get("ownerId", ""))
            perm_owner = extract_owner_from_permissions(
                list(existing.get("$permissions", []))
            )
            if existing_owner != user_id or perm_owner != user_id:
                return {"ok": False, "error": "Forbidden"}, 403
        row_id = requested_id
    else:
        row_id = str(uuid.uuid4())

    try:
        clean_body, clean_parent = validate_entry_payload(
            collection,
            row_id=row_id,
            owner_id=user_id,
            body=body,
            parent_id=parent_id,
        )
    except ValidationError as exc:
        return {"ok": False, "error": str(exc)}, 400

    real_name = mask_profanity(client.get_user_display_name(user_id))
    client.upsert_row(
        database_id,
        collection,
        row_id,
        {
            "ownerId": user_id,
            "name": real_name,
            "body": clean_body,
            "parentId": clean_parent,
        },
        user_id,
    )
    return {"ok": True, "id": row_id}, 200


def main(context):
    endpoint = os.environ.get("APPWRITE_FUNCTION_API_ENDPOINT", "")
    project_id = os.environ.get("APPWRITE_FUNCTION_PROJECT_ID", "")
    api_key = os.environ.get("APPWRITE_API_KEY", "")
    database_id = os.environ.get("APPWRITE_DATABASE_ID", "rahyar")
    if not endpoint or not project_id or not api_key:
        return context.res.json({"ok": False, "error": "Server config missing"}, 500)

    client = ServerClient(endpoint, project_id, api_key)
    headers = _normalized_headers(context)
    if headers.get("x-appwrite-event"):
        result = handle_event(context, client, database_id)
        return context.res.json(result, 200)

    result, status = handle_http(context, client, database_id)
    return context.res.json(result, status)
