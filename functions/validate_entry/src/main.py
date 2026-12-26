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
USER_PERMISSION_RE = re.compile(r'^(?:update|delete)\("user:([^"]+)"\)$')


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
    collection = str(payload.get("collection", ""))
    body = str(payload.get("body", ""))
    parent_id = str(payload.get("parentId", ""))

    requested_id = str(payload.get("id") or "").strip()
    if collection == "scores":
        row_id = user_id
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

    real_name = client.get_user_display_name(user_id)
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
