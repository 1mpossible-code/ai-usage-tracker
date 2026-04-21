#!/usr/bin/env python3
import argparse
import json
import os
import sqlite3
import subprocess
import urllib.request
import urllib.error
from typing import Dict, List, Optional, Tuple

from cursor_parser import parse_cursor_bundle

DASHBOARD_URL = "https://cursor.com/dashboard"


def normalize_cookie_header(value: str) -> str:
    raw = (value or "").strip()
    if not raw:
        return ""
    # If user pasted only the token value (no cookie name), assume Workos token.
    if "=" not in raw:
        return f"WorkosCursorSessionToken={raw}"
    return raw


def load_file_if_exists(path: str) -> str:
    if os.path.isfile(path):
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    return ""


def discover_cursor_app_tokens() -> Dict[str, str]:
    db_path = os.path.expanduser("~/Library/Application Support/Cursor/User/globalStorage/state.vscdb")
    if not os.path.isfile(db_path):
        return {}

    try:
        conn = sqlite3.connect(db_path)
        cur = conn.cursor()
        cur.execute(
            "select key, value from ItemTable where key in ('cursorAuth/accessToken','cursorAuth/refreshToken')"
        )
        rows = cur.fetchall()
    except Exception:
        return {}
    finally:
        try:
            conn.close()
        except Exception:
            pass

    tokens: Dict[str, str] = {}
    for key, value in rows:
        if isinstance(value, str) and value.strip():
            tokens[key] = value.strip()
    return tokens


def discover_local_cursor_header_script() -> Optional[Tuple[str, Dict[str, str]]]:
    script_dir = os.path.dirname(os.path.abspath(__file__))
    bundled_neighbor = os.path.normpath(os.path.join(script_dir, "..", "cursor_local_quota.sh"))
    candidates = [
        bundled_neighbor,
        os.path.join(os.getcwd(), "cursor_local_quota.sh"),
    ]
    for path in candidates:
        if not os.path.isfile(path) or not os.access(path, os.X_OK):
            continue
        try:
            output = subprocess.check_output([path], text=True, timeout=10)
            payload = json.loads(output)
            if isinstance(payload, dict) and isinstance(payload.get("Cookie"), str) and payload.get("Cookie"):
                return (f"script:{path}", payload)
        except Exception:
            continue
    return None


def build_cookie_candidates(args: argparse.Namespace) -> List[Tuple[str, str, Dict[str, str]]]:
    candidates: List[Tuple[str, str, Dict[str, str]]] = []

    if args.cookie_header.strip():
        header = normalize_cookie_header(args.cookie_header.strip())
        candidates.append(("arg:--cookie-header", header, {"Cookie": header}))

    env_header = os.environ.get("CURSOR_COOKIE_HEADER", "").strip()
    if env_header:
        header = normalize_cookie_header(env_header)
        candidates.append(("env:CURSOR_COOKIE_HEADER", header, {"Cookie": header}))

    env_token = os.environ.get("CURSOR_SESSION_TOKEN", "").strip()
    if env_token:
        header = f"WorkosCursorSessionToken={env_token}"
        candidates.append(("env:CURSOR_SESSION_TOKEN", header, {"Cookie": header}))

    for path in [
        os.path.expanduser("~/.cursor_cookie"),
        os.path.join(os.getcwd(), ".cursor_cookie"),
    ]:
        value = load_file_if_exists(path)
        if value:
            header = normalize_cookie_header(value)
            candidates.append((f"file:{path}", header, {"Cookie": header}))

    # Best-effort local Cursor app token discovery
    local_script = discover_local_cursor_header_script()
    if local_script:
        source, headers = local_script
        candidates.append((source, headers["Cookie"], headers))

    tokens = discover_cursor_app_tokens()
    access = tokens.get("cursorAuth/accessToken")
    refresh = tokens.get("cursorAuth/refreshToken")
    if access:
        h = f"WorkosCursorSessionToken={access}"
        candidates.append(("cursor-app:accessToken->WorkosCursorSessionToken", h, {"Cookie": h}))
        h2 = f"__Secure-next-auth.session-token={access}"
        candidates.append(("cursor-app:accessToken->__Secure-next-auth.session-token", h2, {"Cookie": h2}))
    if refresh:
        h = f"WorkosCursorSessionToken={refresh}"
        candidates.append(("cursor-app:refreshToken->WorkosCursorSessionToken", h, {"Cookie": h}))

    # dedupe by exact cookie header
    seen = set()
    unique: List[Tuple[str, str, Dict[str, str]]] = []
    for source, header, headers in candidates:
        if header not in seen:
            seen.add(header)
            unique.append((source, header, headers))

    return unique


def fetch_json(url: str, headers: Dict[str, str], method: str = "GET", body: Optional[dict] = None):
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")

    req = urllib.request.Request(url, method=method, data=data)
    req.add_header("Accept", "application/json")
    req.add_header("User-Agent", headers.get("User-Agent", "AIUsageTracker/0.1.0"))
    for key, value in headers.items():
        if key.lower() == "user-agent":
            continue
        req.add_header(key, value)
    if body is not None:
        req.add_header("Content-Type", headers.get("Content-Type", "application/json"))

    try:
        with urllib.request.urlopen(req, timeout=12) as resp:
            body = resp.read().decode("utf-8", errors="replace")
            code = int(resp.status)
    except urllib.error.HTTPError as e:
        code = int(e.code)
        body = e.read().decode("utf-8", errors="replace")
    except Exception as e:
        return None, 0, str(e)

    try:
        parsed = json.loads(body) if body.strip() else None
    except Exception:
        parsed = {"_raw": body[:2000]}
    return parsed, code, ""


def try_fetch_with_cookie(request_headers: Dict[str, str]):
    auth_me, auth_code, auth_err = fetch_json("https://cursor.com/api/auth/me", request_headers)
    if auth_err:
        return None, None, None, 0, 0, 0, auth_err

    # Primary endpoint used by dashboard UI
    dashboard_period, dashboard_code, dashboard_err = fetch_json(
        "https://cursor.com/api/dashboard/get-current-period-usage",
        request_headers,
        method="POST",
        body={}
    )

    usage_summary, summary_code, summary_err = fetch_json("https://cursor.com/api/usage-summary", request_headers)

    # If both usage endpoints failed at network layer, stop here.
    if dashboard_err and summary_err:
        return auth_me, None, None, auth_code, 0, 0, f"dashboard+summary failed: {dashboard_err}; {summary_err}"

    user_id = None
    if isinstance(auth_me, dict):
        user_id = auth_me.get("id") or auth_me.get("user", {}).get("id")

    usage_legacy = None
    legacy_code = 0
    if user_id:
        usage_legacy, legacy_code, _ = fetch_json(f"https://cursor.com/api/usage?user={user_id}", request_headers)

    return auth_me, usage_summary, dashboard_period, auth_code, summary_code, dashboard_code, "", usage_legacy, legacy_code


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cookie-header", default="")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        fixture = {
            "auth_me": {"email": "dev@example.com", "name": "Dev"},
            "auth_me_http": 200,
            "usage_summary_http": 200,
            "usage_summary": {
                "plan": "Pro",
                "included": {
                    "percent_remaining": 73,
                    "remaining": 548,
                    "entitlement": 750,
                    "reset_at": "2026-05-01T00:00:00.000Z",
                },
                "on_demand": {
                    "used_percent": 32,
                    "remaining": 68,
                    "entitlement": 100,
                },
            },
            "usage_legacy": None,
        }
        print(json.dumps(parse_cursor_bundle(fixture)))
        return

    candidates = build_cookie_candidates(args)
    if not candidates:
        print(json.dumps({
            "provider": "cursor",
            "status": "requires_auth",
            "message": "Missing Cursor cookie. Set CURSOR_COOKIE_HEADER or CURSOR_SESSION_TOKEN, or create ~/.cursor_cookie.",
            "dashboardURL": DASHBOARD_URL,
        }))
        return

    errors = []
    for source, cookie_header, request_headers in candidates:
        result = try_fetch_with_cookie(request_headers)

        # tuple shape when request-layer error happens
        if len(result) == 7:
            auth_me, usage_summary, dashboard_period, auth_code, summary_code, dashboard_code, err = result
            errors.append({"source": source, "error": err, "authHTTP": auth_code, "summaryHTTP": summary_code, "dashboardHTTP": dashboard_code})
            continue

        auth_me, usage_summary, dashboard_period, auth_code, summary_code, dashboard_code, err, usage_legacy, legacy_code = result
        bundle = {
            "auth_me": auth_me,
            "auth_me_http": auth_code,
            "usage_summary": usage_summary,
            "usage_summary_http": summary_code,
            "dashboard_current_period": dashboard_period,
            "dashboard_current_period_http": dashboard_code,
            "usage_legacy": usage_legacy,
            "usage_legacy_http": legacy_code,
        }
        parsed = parse_cursor_bundle(bundle)

        # success path
        if parsed.get("status") == "available":
            parsed["rawSummary"] = parsed.get("rawSummary") or {}
            parsed["rawSummary"]["authSource"] = source
            print(json.dumps(parsed))
            return

        errors.append({
            "source": source,
            "status": parsed.get("status"),
            "message": parsed.get("message"),
            "authHTTP": auth_code,
            "summaryHTTP": summary_code,
            "dashboardHTTP": dashboard_code,
        })

    print(json.dumps({
        "provider": "cursor",
        "status": "requires_auth",
        "message": "Could not authenticate Cursor usage endpoints with discovered/local cookies. Provide a browser cookie from cursor.com.",
        "dashboardURL": DASHBOARD_URL,
        "attempts": errors[:6],
        "hint": "Open cursor.com in browser, copy Cookie header containing WorkosCursorSessionToken or next-auth session token, then set CURSOR_COOKIE_HEADER.",
    }))


if __name__ == "__main__":
    main()
