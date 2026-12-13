#!/usr/bin/env python3
"""check_mcp.py — Playwright's test MCP server, as stage-agents.sh staged it for Playwright's healer, runs the
healer's own loop: for tests/playwright-healer/run.sh, with a real Playwright and Chromium.

It starts the server the way the engine does (the playwright-test entry of the staged .mcp.json, in the repository)
and talks MCP to it over stdio, as a minimal client:
  - tools/list must offer every MCP tool the staged healer may use (TOOLS_FILE, a JSON list of tool names);
  - test_run must report "logs in" failing and "shows the title" passing;
  - test_debug on "logs in" must pause on its error, with a page snapshot that shows the "Log in" button;
  - browser_snapshot must show that button on the paused page.

The server runs in a process group of its own: npx, Playwright's test server and the test workers it starts
(Chromium gets groups of its own, and a worker closes it as it shuts down). At the end, after an error, a SIGINT or a
SIGTERM too, the whole group gets SIGTERM, and SIGKILL if it is still there STOP_TIMEOUT seconds later, and the
script returns only once no process of the group is left. Stopping npx alone left a test worker running, still
writing test-results/ into the repository while run.sh deleted it ("Directory not empty"). POSIX only.

Usage: python3 check_mcp.py REPO TOOLS_FILE
Exit code 0 when every check passes, 1 otherwise; prints each call's result (shortened).
"""

import json
import os
import queue
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

TIMEOUT = 180  # seconds per request: test_run and test_debug launch a browser
STOP_TIMEOUT = 30  # seconds the server's process group gets to end, after SIGTERM and again after SIGKILL


def group_ended(proc, seconds):
    """Waits up to `seconds` until no process of the server's group is left; True once none is."""
    deadline = time.monotonic() + seconds
    while True:
        proc.poll()  # reaps npx once it has ended: until then it stays in the group as a zombie
        try:
            os.killpg(proc.pid, 0)
        except ProcessLookupError:
            return True
        if time.monotonic() >= deadline:
            return False
        time.sleep(0.1)


def stop(proc):
    """Ends the server's whole process group and waits until it is gone. Returns a problem, or None."""
    started = time.monotonic()
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(proc.pid, sig)
        except ProcessLookupError:
            pass  # no process of the group is left
        if group_ended(proc, STOP_TIMEOUT):
            print(f"check_mcp: the server's process group has ended ({signal.Signals(sig).name}, "
                  f"{time.monotonic() - started:.1f} s)")
            return None
    return f"processes of the server's group {proc.pid} were still running {STOP_TIMEOUT} s after SIGKILL"


def main(repo, tools_file):
    server = json.loads((repo / ".mcp.json").read_text(encoding="utf-8"))["mcpServers"]["playwright-test"]
    wanted = json.loads(Path(tools_file).read_text(encoding="utf-8"))
    print(f"check_mcp: starting {' '.join([server['command'], *server.get('args', [])])} in {repo}")
    # A SIGTERM ends the script through the finally below too, so the server's group never outlives it.
    signal.signal(signal.SIGTERM, lambda signum, frame: sys.exit(128 + signum))
    proc = subprocess.Popen([server["command"], *server.get("args", [])], cwd=repo, stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, text=True, encoding="utf-8", bufsize=1, start_new_session=True)
    lines = queue.Queue()
    threading.Thread(target=lambda: [lines.put(line) for line in proc.stdout], daemon=True).start()
    ids = iter(range(1, 1000))

    def request(method, params=None):
        number = next(ids)
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": number, "method": method, "params": params or {}}) + "\n")
        proc.stdin.flush()
        while True:
            message = json.loads(lines.get(timeout=TIMEOUT))
            if message.get("id") == number:
                if "error" in message:
                    raise RuntimeError(f"{method}: {message['error']}")
                return message["result"]

    def call(tool, arguments):
        result = request("tools/call", {"name": tool, "arguments": arguments})
        text = "\n".join(item.get("text", "") for item in result.get("content", []) if isinstance(item, dict))
        print(f"--- {tool} {json.dumps(arguments)}{' (error)' if result.get('isError') else ''}\n{text[:1500]}")
        return text, bool(result.get("isError"))

    problems = []
    try:
        info = request("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                      "clientInfo": {"name": "agentic-qa-check", "version": "0"}})
        print(f"check_mcp: server {info.get('serverInfo')}")
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        proc.stdin.flush()
        offered = {tool["name"] for tool in request("tools/list")["tools"]}
        print(f"check_mcp: the server offers {len(offered)} tools; the staged healer may use {len(wanted)}: "
              f"{', '.join(wanted)}")
        missing = sorted(set(wanted) - offered)
        if missing:
            problems.append(f"the server doesn't offer tools the healer lists: {', '.join(missing)}")

        listing, _ = call("test_list", {})
        found = re.search(r"\[id=([^\]]+)\][^\n]*› logs in", listing)
        if not found:
            problems.append("test_list doesn't list 'logs in'")
        ran, _ = call("test_run", {"locations": ["tests/login.spec.ts"]})
        if not re.search(r"1 failed", ran) or "logs in" not in ran or not re.search(r"1 passed", ran):
            problems.append("test_run must report 'logs in' failing and 'shows the title' passing")
        if found:
            paused, error = call("test_debug", {"test": {"id": found.group(1), "title": "logs in"}})
            if error or "Paused on error" not in paused or 'button "Log in"' not in paused:
                problems.append("test_debug must pause on the error, with a snapshot that shows the 'Log in' button")
            snapshot, error = call("browser_snapshot", {})
            if error or 'button "Log in"' not in snapshot:
                problems.append("browser_snapshot must show the 'Log in' button on the paused page")
    except (RuntimeError, queue.Empty, ValueError, KeyError) as exc:
        problems.append(f"the MCP session failed: {exc!r}")
    finally:
        problem = stop(proc)
        if problem:
            problems.append(problem)
    for problem in problems:
        print(f"FAIL: {problem}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1]), sys.argv[2]))
