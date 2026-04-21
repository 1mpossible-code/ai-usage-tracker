#!/usr/bin/env python3
import base64
import json
import os
import sqlite3
import urllib.parse
from typing import Optional, Tuple, Dict, Any


def _decode_jwt_payload(token: str) -> Dict[str, Any]:
    parts = token.split(".")
    if len(parts) != 3:
        raise ValueError("Invalid JWT format")

    payload_b64 = parts[1]
    padding = "=" * (-len(payload_b64) % 4)
    payload_bytes = base64.urlsafe_b64decode(payload_b64 + padding)
    payload = json.loads(payload_bytes.decode("utf-8"))
    if not isinstance(payload, dict):
        raise ValueError("JWT payload is not an object")
    return payload


def read_cursor_access_token(
    db_path: Optional[str] = None,
) -> Tuple[str, str]:
    if db_path is None:
        db_path = os.path.expanduser(
            "~/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
        )

    if not os.path.isfile(db_path):
        raise FileNotFoundError(f"Cursor DB not found: {db_path}")

    conn = sqlite3.connect(db_path)
    try:
        cur = conn.cursor()
        cur.execute(
            "SELECT value FROM ItemTable WHERE key = ? LIMIT 1",
            ("cursorAuth/accessToken",),
        )
        row = cur.fetchone()
    finally:
        conn.close()

    if not row or not isinstance(row[0], str) or not row[0].strip():
        raise RuntimeError("cursorAuth/accessToken not found in state.vscdb")

    access_token = row[0].strip()
    payload = _decode_jwt_payload(access_token)

    user_id = payload.get("sub")
    if not isinstance(user_id, str) or not user_id:
        raise RuntimeError("JWT payload missing 'sub'")

    return access_token, user_id


def build_workos_cookie_value(access_token: str, user_id: str) -> str:
    raw_value = f"{user_id}::{access_token}"
    return urllib.parse.quote(raw_value, safe="")


def build_workos_cookie_header(
    db_path: Optional[str] = None,
) -> Dict[str, str]:
    access_token, user_id = read_cursor_access_token(db_path)
    cookie_value = build_workos_cookie_value(access_token, user_id)
    return {
        "Cookie": f"WorkosCursorSessionToken={cookie_value}",
        "Origin": "https://cursor.com",
        "Referer": "https://cursor.com/dashboard",
        "Accept": "application/json",
        "User-Agent": "Mozilla/5.0",
    }


if __name__ == "__main__":
    headers = build_workos_cookie_header()
    print(json.dumps(headers, indent=2))
