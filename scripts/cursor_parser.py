#!/usr/bin/env python3
import json
import re
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple


def _as_dict(value: Any) -> Dict[str, Any]:
    return value if isinstance(value, dict) else {}


def _walk(obj: Any, path: str = ""):
    if isinstance(obj, dict):
        yield path, obj
        for key, value in obj.items():
            child = f"{path}.{key}" if path else key
            yield from _walk(value, child)
    elif isinstance(obj, list):
        for idx, value in enumerate(obj):
            child = f"{path}[{idx}]"
            yield from _walk(value, child)


def _pick_number(d: Dict[str, Any], keys: List[str]) -> Optional[float]:
    for key in keys:
        if key in d and d[key] is not None:
            try:
                return float(d[key])
            except Exception:
                pass
    return None


def _title_from_path(path: str) -> str:
    if not path:
        return "Usage"
    tail = path.split(".")[-1]
    tail = re.sub(r"\[\d+\]", "", tail)
    tail = tail.replace("_", " ").strip()
    if not tail:
        return "Usage"
    return tail.title()


def _to_iso_date(value: Any) -> Optional[str]:
    if value is None:
        return None

    if isinstance(value, str):
        raw = value.strip()
        if raw == "":
            return None
        if re.fullmatch(r"\d+", raw):
            try:
                num = int(raw)
                if num > 10_000_000_000:  # likely milliseconds
                    num = num / 1000
                return datetime.fromtimestamp(num, tz=timezone.utc).isoformat().replace("+00:00", "Z")
            except Exception:
                return raw
        return raw

    if isinstance(value, (int, float)):
        num = float(value)
        if num > 10_000_000_000:  # likely milliseconds
            num = num / 1000
        if num > 1_000_000_000:
            return datetime.fromtimestamp(num, tz=timezone.utc).isoformat().replace("+00:00", "Z")
    return None


def _metric_from_dict(path: str, d: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    percent_remaining = _pick_number(d, [
        "percent_remaining", "percentRemaining", "remaining_percent", "remainingPercent"
    ])
    used_percent = _pick_number(d, ["used_percent", "usedPercent"])

    remaining = _pick_number(d, ["remaining", "quota_remaining", "remaining_count"])
    entitlement = _pick_number(d, ["entitlement", "limit", "quota_limit", "total", "allowance"])
    used_count = _pick_number(d, ["used", "consumed", "usage", "used_count"])

    # derive missing count fields
    if remaining is None and entitlement is not None and used_count is not None:
        remaining = max(0.0, entitlement - used_count)

    # derive missing percentages
    if percent_remaining is None and used_percent is not None:
        percent_remaining = max(0.0, min(100.0, 100.0 - used_percent))
    if used_percent is None and percent_remaining is not None:
        used_percent = max(0.0, min(100.0, 100.0 - percent_remaining))

    if percent_remaining is None and remaining is not None and entitlement not in (None, 0):
        percent_remaining = max(0.0, min(100.0, (remaining / entitlement) * 100.0))
    if used_percent is None and percent_remaining is not None:
        used_percent = max(0.0, min(100.0, 100.0 - percent_remaining))

    has_signal = any(v is not None for v in [percent_remaining, used_percent]) or (
        remaining is not None and entitlement is not None
    )
    if not has_signal:
        return None

    title = _title_from_path(path)
    if title.lower() in {"usage", "quotasnapshots", "quotas", "summary"}:
        title = "Usage"

    detail_parts: List[str] = []
    if remaining is not None and entitlement not in (None, 0):
        # show remaining/entitlement by default
        detail_parts.append(f"{int(remaining)}/{int(entitlement)} remaining")
    elif remaining is not None:
        detail_parts.append(f"{int(remaining)} remaining")

    reset = _to_iso_date(d.get("resetAt") or d.get("reset_at") or d.get("quota_reset_at") or d.get("reset"))
    if reset:
        detail_parts.append(f"resets {reset}")

    metric_id = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-") or "usage"

    return {
        "id": metric_id,
        "title": title,
        "remainingPercent": percent_remaining,
        "usedPercent": used_percent,
        "detailText": " · ".join(detail_parts) if detail_parts else None,
        "resetAt": reset,
        "remaining": int(remaining) if remaining is not None else None,
        "entitlement": int(entitlement) if entitlement is not None else None,
        "_path": path,
    }


def _extract_dashboard_period_metrics(current_period: Any) -> List[Dict[str, Any]]:
    data = _as_dict(current_period)
    if not data:
        return []

    plan_usage = _as_dict(data.get("planUsage"))
    if not plan_usage:
        return []

    reset_at = _to_iso_date(data.get("billingCycleEnd"))
    metrics: List[Dict[str, Any]] = []

    limit = _pick_number(plan_usage, ["limit"])
    included_spend = _pick_number(plan_usage, ["includedSpend"])
    total_percent_used = _pick_number(plan_usage, ["totalPercentUsed"])
    api_percent_used = _pick_number(plan_usage, ["apiPercentUsed"])

    if total_percent_used is not None:
        used = max(0.0, min(100.0, total_percent_used))
        remaining = max(0.0, min(100.0, 100.0 - used))

        included_remaining = None
        included_detail = []
        if limit not in (None, 0) and included_spend is not None:
            included_remaining = max(0.0, limit - included_spend)
            included_detail.append(
                f"${included_spend / 100:.2f} of ${limit / 100:.2f} included usage consumed"
            )
        elif limit not in (None, 0):
            included_detail.append(f"${limit / 100:.2f} included usage budget")

        if reset_at:
            included_detail.append(f"resets {reset_at}")

        metrics.append({
            "id": "monthly-spend",
            "title": "Included Usage Budget",
            "remainingPercent": remaining,
            "usedPercent": used,
            "detailText": " · ".join(included_detail) if included_detail else None,
            "resetAt": reset_at,
            "remaining": int(included_remaining) if included_remaining is not None else None,
            "entitlement": int(limit) if limit not in (None, 0) else None,
        })

    if api_percent_used is not None:
        api_used = max(0.0, min(100.0, api_percent_used))
        api_remaining = max(0.0, min(100.0, 100.0 - api_used))
        detail = [f"API usage"]
        if reset_at:
            detail.append(f"resets {reset_at}")
        metrics.append({
            "id": "api-usage",
            "title": "API Usage",
            "remainingPercent": api_remaining,
            "usedPercent": api_used,
            "detailText": " · ".join(detail),
            "resetAt": reset_at,
            "remaining": None,
            "entitlement": None,
        })

    return metrics


def _extract_metrics(summary: Any, legacy: Any) -> List[Dict[str, Any]]:
    candidates: List[Dict[str, Any]] = []

    for root in [summary, legacy]:
        for path, d in _walk(root):
            metric = _metric_from_dict(path, d)
            if metric:
                candidates.append(metric)

    # dedupe by id+title and prefer richer entries
    dedup: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for metric in candidates:
        key = (metric["id"], metric["title"])
        score = sum(1 for k in ["remainingPercent", "usedPercent", "remaining", "entitlement", "resetAt"] if metric.get(k) is not None)
        prev = dedup.get(key)
        if prev is None:
            dedup[key] = metric
        else:
            prev_score = sum(1 for k in ["remainingPercent", "usedPercent", "remaining", "entitlement", "resetAt"] if prev.get(k) is not None)
            if score > prev_score:
                dedup[key] = metric

    metrics = list(dedup.values())

    # title normalization for likely Cursor labels
    for m in metrics:
        t = m["title"].lower()
        p = (m.get("_path") or "").lower()
        if "included" in t or "included" in p:
            m["title"] = "Included Usage Budget"
            m["id"] = "monthly-spend"
        elif "on demand" in t or "ondemand" in t or "on_demand" in p:
            m["title"] = "On-Demand Usage"
        elif "fast" in t and "request" in t:
            m["title"] = "Fast Requests"
        elif t in {"primary", "secondary", "plan"}:
            m["title"] = "Included Usage Budget"
            m["id"] = "monthly-spend"

    # drop generic placeholders when we have stronger labels
    if len(metrics) > 1:
        metrics = [m for m in metrics if m["title"] != "Usage"] or metrics

    def rank(m: Dict[str, Any]) -> Tuple[int, float]:
        title = m["title"].lower()
        if "included" in title:
            pri = 0
        elif "fast" in title:
            pri = 1
        elif "on-demand" in title:
            pri = 2
        else:
            pri = 5
        rp = m.get("remainingPercent")
        rp = rp if isinstance(rp, (int, float)) else 101
        return pri, float(rp)

    metrics.sort(key=rank)
    for m in metrics:
        m.pop("_path", None)
    return metrics[:4]


def parse_cursor_bundle(bundle: Dict[str, Any]) -> Dict[str, Any]:
    auth_me = _as_dict(bundle.get("auth_me"))
    usage_summary = bundle.get("usage_summary")
    usage_legacy = bundle.get("usage_legacy")
    dashboard_period = bundle.get("dashboard_current_period")

    auth_http = int(bundle.get("auth_me_http", 0) or 0)
    summary_http = int(bundle.get("usage_summary_http", 0) or 0)
    dashboard_http = int(bundle.get("dashboard_current_period_http", 0) or 0)

    if auth_http in (401, 403) or summary_http in (401, 403) or dashboard_http in (401, 403):
        return {
            "provider": "cursor",
            "status": "requires_auth",
            "message": "Cursor authentication failed. Provide a valid session cookie.",
            "dashboardURL": "https://cursor.com/dashboard",
        }

    metrics = _extract_dashboard_period_metrics(dashboard_period)
    if not metrics:
        metrics = _extract_metrics(usage_summary, usage_legacy)

    email = auth_me.get("email") or auth_me.get("user", {}).get("email")
    name = auth_me.get("name") or auth_me.get("user", {}).get("name")
    plan = None
    if isinstance(usage_summary, dict):
        plan = usage_summary.get("plan") or usage_summary.get("plan_name")
        if isinstance(plan, dict):
            plan = plan.get("name")

    account_parts = [part for part in [name, email] if part]
    account_label = " · ".join(account_parts) if account_parts else None
    if plan:
        account_label = f"{plan} · {account_label}" if account_label else str(plan)

    if not metrics:
        return {
            "provider": "cursor",
            "status": "unavailable",
            "message": "Cursor usage response did not include parseable quota metrics.",
            "accountLabel": account_label,
            "dashboardURL": "https://cursor.com/dashboard",
            "rawSummary": {
                "authHTTP": auth_http,
                "summaryHTTP": summary_http,
                "dashboardHTTP": dashboard_http,
            },
        }

    return {
        "provider": "cursor",
        "status": "available",
        "accountLabel": account_label,
        "dashboardURL": "https://cursor.com/dashboard",
        "metrics": metrics,
        "rawSummary": {
            "authHTTP": auth_http,
            "summaryHTTP": summary_http,
            "dashboardHTTP": dashboard_http,
        },
    }


if __name__ == "__main__":
    import sys
    data = json.load(sys.stdin)
    print(json.dumps(parse_cursor_bundle(data)))
