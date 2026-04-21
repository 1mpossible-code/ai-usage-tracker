#!/usr/bin/env python3
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
from cursor_parser import parse_cursor_bundle


class CursorParserTests(unittest.TestCase):
    def test_requires_auth_from_http_codes(self):
        out = parse_cursor_bundle({
            "auth_me_http": 401,
            "usage_summary_http": 401,
            "auth_me": {"message": "Unauthorized"},
            "usage_summary": {"message": "Unauthorized"},
        })
        self.assertEqual(out["status"], "requires_auth")

    def test_parse_modern_usage_summary(self):
        out = parse_cursor_bundle({
            "auth_me": {"email": "dev@example.com", "name": "Dev"},
            "auth_me_http": 200,
            "usage_summary_http": 200,
            "usage_summary": {
                "plan": "Pro",
                "included_usage": {
                    "percent_remaining": 73,
                    "remaining": 548,
                    "entitlement": 750,
                    "reset_at": "2026-05-01T00:00:00.000Z",
                },
                "on_demand_usage": {
                    "used_percent": 32,
                    "remaining": 68,
                    "entitlement": 100,
                },
            },
            "usage_legacy": None,
        })
        self.assertEqual(out["status"], "available")
        self.assertGreaterEqual(len(out["metrics"]), 1)
        included = next(m for m in out["metrics"] if m["id"] == "monthly-spend")
        self.assertEqual(included["title"], "Included Usage Budget")

    def test_parse_legacy_usage_shape(self):
        out = parse_cursor_bundle({
            "auth_me": {"email": "dev@example.com"},
            "auth_me_http": 200,
            "usage_summary_http": 200,
            "usage_summary": {},
            "usage_legacy": {
                "fast_requests": {
                    "remaining": 200,
                    "limit": 300,
                    "percent_remaining": 66.6,
                }
            },
        })
        self.assertEqual(out["status"], "available")
        self.assertTrue(any(m.get("remaining") == 200 for m in out["metrics"]))

    def test_parse_dashboard_current_period_shape(self):
        out = parse_cursor_bundle({
            "auth_me": {"email": "dev@example.com"},
            "auth_me_http": 200,
            "usage_summary_http": 200,
            "dashboard_current_period_http": 200,
            "dashboard_current_period": {
                "billingCycleStart": "1775840908000",
                "billingCycleEnd": "1778432908000",
                "planUsage": {
                    "totalSpend": 2326,
                    "includedSpend": 2000,
                    "limit": 2000,
                    "totalPercentUsed": 25.8444444444,
                    "autoPercentUsed": 12.0,
                    "apiPercentUsed": 51.6888888888,
                },
            },
            "usage_summary": {},
            "usage_legacy": None,
        })
        self.assertEqual(out["status"], "available")
        metrics = {m["id"]: m for m in out["metrics"]}
        self.assertEqual(metrics["cursor-total"]["title"], "Total")
        self.assertEqual(metrics["cursor-auto"]["title"], "Auto")
        self.assertEqual(metrics["cursor-api"]["title"], "API")
        self.assertNotIn("$", metrics["cursor-total"]["detailText"] or "")
        self.assertIn("26% used", metrics["cursor-total"]["detailText"] or "")
        self.assertIn("52% used", metrics["cursor-api"]["detailText"] or "")

    def test_unavailable_when_no_parseable_metrics(self):
        out = parse_cursor_bundle({
            "auth_me": {"email": "dev@example.com"},
            "auth_me_http": 200,
            "usage_summary_http": 200,
            "dashboard_current_period_http": 200,
            "usage_summary": {"foo": "bar"},
            "usage_legacy": {"x": 1},
        })
        self.assertEqual(out["status"], "unavailable")


if __name__ == "__main__":
    unittest.main()
