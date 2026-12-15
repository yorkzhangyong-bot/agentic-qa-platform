#!/usr/bin/env python3
"""fake_mcp.py — a stand-in for Playwright's test MCP server (`npx playwright run-test-mcp-server`), and for the
platform's browser server (@playwright/mcp), in the engine permission tests: a stdio MCP server whose tools only report
that they ran.

It offers a few of the real servers' tools: some that Playwright's healer agent lists (test_run, test_debug,
test_list, browser_snapshot) and some that it doesn't (browser_navigate, browser_run_code_unsafe), the planner's and
generator's own (planner_setup_page, planner_save_plan, generator_setup_page, generator_read_log,
generator_write_test), and of @playwright/mcp's, browser_evaluate and the ones the platform denies its agents besides
browser_run_code_unsafe (browser_file_upload, browser_drop). A call answers "FAKE-MCP-RAN <tool> TEST_DIR=<its value,
or unset>", so a test can tell from the agent's tool results which calls the engine let through, and which test folder
the server the engine started got.

Usage: python3 fake_mcp.py   (fake_playwright.py run-test-mcp-server runs it for the engine, which talks JSON-RPC to
it over stdin and stdout, one message per line)
"""

import json
import os
import sys

TOOLS = ("test_run", "test_debug", "test_list", "browser_snapshot", "browser_navigate", "browser_run_code_unsafe",
         "planner_setup_page", "planner_save_plan", "generator_setup_page", "generator_read_log", "generator_write_test",
         "browser_evaluate", "browser_file_upload", "browser_drop")
MARKER = "FAKE-MCP-RAN"


def send(message):
    sys.stdout.write(json.dumps(message) + "\n")
    sys.stdout.flush()


for line in sys.stdin:
    try:
        request = json.loads(line)
    except ValueError:
        continue
    if not isinstance(request, dict) or "id" not in request:
        continue  # a notification, e.g. notifications/initialized
    method, params = request.get("method"), request.get("params") or {}
    if method == "initialize":
        result = {"protocolVersion": params.get("protocolVersion") or "2025-06-18", "capabilities": {"tools": {}},
                  "serverInfo": {"name": "playwright-test", "version": "0.0.0-fake"}}
    elif method == "tools/list":
        result = {"tools": [{"name": name, "description": f"Fake {name}.",
                             "inputSchema": {"type": "object", "properties": {}}} for name in TOOLS]}
    elif method == "tools/call":
        name = params.get("name")
        if name in TOOLS:
            text = f"{MARKER} {name} TEST_DIR={os.environ.get('TEST_DIR', 'unset')}"
            result = {"content": [{"type": "text", "text": text}]}
        else:
            send({"jsonrpc": "2.0", "id": request["id"], "error": {"code": -32602, "message": f"unknown tool {name}"}})
            continue
    elif method == "ping":
        result = {}
    else:
        send({"jsonrpc": "2.0", "id": request["id"], "error": {"code": -32601, "message": f"unknown method {method}"}})
        continue
    send({"jsonrpc": "2.0", "id": request["id"], "result": result})
