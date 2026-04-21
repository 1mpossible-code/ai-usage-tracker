#!/bin/bash
set -euo pipefail

API_URL="https://api.github.com/copilot_internal/user"
DASHBOARD_URL="https://github.com/settings/copilot"

json_error() {
  local status="$1"
  local message="$2"
  python3 - "$status" "$message" <<'PY'
import json, sys
status = sys.argv[1]
message = sys.argv[2]
print(json.dumps({
    "provider": "copilot",
    "status": status,
    "message": message,
}))
PY
}

if ! command -v gh >/dev/null 2>&1; then
  json_error "unavailable" "GitHub CLI (gh) is not installed."
  exit 0
fi

if ! gh auth status >/dev/null 2>&1; then
  json_error "requires_auth" "Run gh auth login first."
  exit 0
fi

TOKEN="$(gh auth token 2>/dev/null || true)"
if [[ -z "$TOKEN" ]]; then
  json_error "requires_auth" "Unable to read GitHub token from gh auth token."
  exit 0
fi

RESPONSE="$(curl -sS \
  -H "Authorization: token $TOKEN" \
  -H "Accept: application/json" \
  -H "Editor-Version: vscode/1.96.2" \
  -H "Editor-Plugin-Version: copilot-chat/0.26.7" \
  -H "User-Agent: GitHubCopilotChat/0.26.7" \
  -H "X-Github-Api-Version: 2025-04-01" \
  "$API_URL")"

if [[ -z "$RESPONSE" ]]; then
  json_error "error" "Empty response from GitHub Copilot endpoint."
  exit 0
fi

printf '%s' "$RESPONSE" | python3 -c '
import json, sys

dashboard_url = sys.argv[1]
raw = sys.stdin.read()

try:
    payload = json.loads(raw)
except Exception as exc:
    print(json.dumps({
        "provider": "copilot",
        "status": "error",
        "message": f"Failed to decode Copilot response: {exc}",
        "raw": raw[:1000],
    }))
    raise SystemExit(0)

if isinstance(payload, dict) and payload.get("message") and not payload.get("quota_snapshots"):
    print(json.dumps({
        "provider": "copilot",
        "status": "error",
        "message": payload.get("message"),
        "raw": payload,
    }))
    raise SystemExit(0)

quota = (payload.get("quota_snapshots") or {}).get("premium_interactions") or {}
percent_remaining = quota.get("percent_remaining")
remaining = quota.get("remaining")
entitlement = quota.get("entitlement")
reset_at = payload.get("quota_reset_date_utc") or payload.get("quota_reset_date")

if percent_remaining is None and remaining is None and entitlement is None:
    print(json.dumps({
        "provider": "copilot",
        "status": "unavailable",
        "message": "Copilot premium interactions quota was not present in the response.",
        "accountLabel": " · ".join([x for x in [payload.get("copilot_plan"), payload.get("login")] if x]),
        "dashboardURL": dashboard_url,
        "raw": payload,
    }))
    raise SystemExit(0)

used_percent = None
if percent_remaining is not None:
    try:
        used_percent = max(0.0, min(100.0, 100.0 - float(percent_remaining)))
        percent_remaining = max(0.0, min(100.0, float(percent_remaining)))
    except Exception:
        used_percent = None

plan = payload.get("copilot_plan") or payload.get("access_type_sku") or "Copilot"
login = payload.get("login")
account_label = " · ".join([x for x in [plan, login] if x])

detail_parts = []
if remaining is not None and entitlement not in (None, 0):
    detail_parts.append(f"{remaining} of {entitlement} remaining")
elif remaining is not None:
    detail_parts.append(f"{remaining} remaining")

if quota.get("unlimited") is True:
    detail_parts.append("unlimited")

if reset_at:
    detail_parts.append(f"resets {reset_at}")

detail_text = " · ".join(detail_parts) if detail_parts else None

result = {
    "provider": "copilot",
    "status": "available",
    "accountLabel": account_label,
    "dashboardURL": dashboard_url,
    "plan": plan,
    "login": login,
    "resetAt": reset_at,
    "metrics": [
        {
            "id": "premium-interactions",
            "title": "Premium Requests",
            "remainingPercent": percent_remaining,
            "usedPercent": used_percent,
            "detailText": detail_text,
            "resetAt": reset_at,
            "remaining": remaining,
            "entitlement": entitlement,
        }
    ],
    "rawSummary": {
        "accessTypeSKU": payload.get("access_type_sku"),
        "chatEnabled": payload.get("chat_enabled"),
        "quotaResetDateUTC": payload.get("quota_reset_date_utc"),
    }
}

print(json.dumps(result))
' "$DASHBOARD_URL"
