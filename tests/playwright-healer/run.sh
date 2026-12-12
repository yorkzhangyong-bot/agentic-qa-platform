#!/usr/bin/env bash
# run.sh — healer: playwright with a real Playwright: the agents its init-agents writes, staged by
# scripts/stage-agents.sh (HEALER=playwright), and its test MCP server running the healer's own loop headless.
#
#   1. A Playwright project (project/, Playwright pinned in package.json) in a git repository, with a test whose
#      locator drifted: the button now reads "Log in".
#   2. For claude and opencode, stage-agents.sh with HEALER=playwright runs the project's `playwright init-agents
#      --loop=<engine>` and stages its healer; its log lists what init-agents wrote. Each engine must get
#      Playwright's healer in place of the platform's, with the same MCP tools and Playwright's test MCP server
#      alone; the provenance must give the project's Playwright version and the hash of each file the healer came
#      from; and no file of init-agents may reach the repository.
#   3. tests/playwright-healer/check_mcp.py: the staged MCP server (npx playwright run-test-mcp-server) must offer
#      every MCP tool the staged healer may use and run its loop headless (test_run, test_debug, browser_snapshot).
#
# Needs network access: npm installs @playwright/test and Playwright downloads Chromium, with its system
# dependencies when CI is set (scripts/install-browsers.sh). ci.yml runs it; locally:
# bash tests/playwright-healer/run.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
repo="$work/repo"
fail() { echo "FAIL: $1" >&2; exit 1; }

mkdir -p "$repo" "$work/tmp"
cp -R "$here/project/." "$repo/"
(cd "$repo" && npm install --no-audit --no-fund --loglevel=error)
git -C "$repo" init -q
git -C "$repo" config core.autocrlf false
git -C "$repo" add -A   # the project and its package-lock.json; .gitignore keeps node_modules/ out
git -C "$repo" -c user.email=ci@example.com -c user.name=ci -c commit.gpgsign=false commit -qm "the project"
if [ -n "${CI:-}" ]; then  # with the system packages, retried; Chromium must launch (scripts/install-browsers.sh)
  (cd "$repo" && FRAMEWORK=playwright BROWSERS=chromium PLATFORM_DIR="$root" bash "$root/scripts/install-browsers.sh" install)
else
  (cd "$repo" && npx playwright install chromium)
fi

for engine in claude opencode; do
  echo "== stage-agents.sh, ENGINE=$engine HEALER=playwright"
  (cd "$repo" && ENGINE="$engine" FRAMEWORK=playwright PLATFORM_DIR="$root" TEST_DIR=tests HEALER=playwright \
    HEALER_PROVENANCE="$work/provenance-$engine.json" TMPDIR="$work/tmp" bash "$root/scripts/stage-agents.sh") \
    || fail "stage-agents.sh with HEALER=playwright failed for $engine"
  echo "Provenance ($engine):"
  cat "$work/provenance-$engine.json"
done

echo "== the staged healers"
python3 - "$repo" "$work" <<'PY' || fail "the staged healers or their provenance are not as expected"
import hashlib
import json
import pathlib
import re
import sys

repo, work = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
problems = []


def expect(condition, message):
    if not condition:
        problems.append(message)


version = json.loads((repo / "node_modules/@playwright/test/package.json").read_text(encoding="utf-8"))["version"]
claude = (repo / ".claude/agents/playwright-test-healer.md").read_text(encoding="utf-8")
head = claude.split("\n---\n", 1)[0]
print(f"Claude Code: .claude/agents/playwright-test-healer.md, front matter:\n{head}\n---")
tools = [tool.strip() for tool in re.search(r"^tools:(.*)$", head, re.M).group(1).split(",")]
claude_mcp = sorted(tool.split("__", 2)[2] for tool in tools if tool.startswith("mcp__playwright-test__"))
expect(claude_mcp and len(claude_mcp) == len([t for t in tools if t.startswith("mcp__")]),
       f"the Claude Code healer's MCP tools are not all playwright-test's: {tools}")
expect(not re.search(r"^model:", head, re.M), "the Claude Code healer still names a model")
opencode = (repo / ".opencode/agents/playwright-test-healer.md").read_text(encoding="utf-8")
print("OpenCode: .opencode/agents/playwright-test-healer.md, front matter:\n"
      + opencode.split("\n---\n", 1)[0] + "\n---")
opencode_mcp = sorted(re.findall(r'^\s+"playwright-test_([A-Za-z0-9_-]+)": allow$', opencode, re.M))
expect(opencode_mcp == claude_mcp, f"the engines' healers get different MCP tools: {claude_mcp} vs {opencode_mcp}")
for path in (".claude/agents/healer.md", ".opencode/agents/healer.md"):
    expect(not (repo / path).exists(), f"the platform's healer was staged too: {path}")
servers = (json.loads((repo / ".mcp.json").read_text(encoding="utf-8"))["mcpServers"],
           json.loads((repo / "opencode.json").read_text(encoding="utf-8"))["mcp"])
print(f"MCP server: .mcp.json {json.dumps(servers[0])}, opencode.json {json.dumps(servers[1])}")
expect(all(list(s) == ["playwright-test"] for s in servers), f"MCP servers: {servers}")
for engine, staged in (("claude", ".claude/agents/playwright-test-healer.md"),
                       ("opencode", ".opencode/agents/playwright-test-healer.md")):
    provenance = json.loads((work / f"provenance-{engine}.json").read_text(encoding="utf-8"))
    pw = provenance.get("playwright") or {}
    expect(pw.get("version") == version and pw.get("command") == f"playwright init-agents --loop={engine}",
           f"{engine} provenance: {pw}")
    expect(provenance.get("sha256") == hashlib.sha256((repo / staged).read_bytes()).hexdigest(),
           f"{engine} provenance: the staged file's hash differs")
    expect(len(pw.get("files") or {}) == 2 and all(re.fullmatch(r"[0-9a-f]{64}", h) for h in pw["files"].values()),
           f"{engine} provenance files: {pw.get('files')}")
(work / "healer-tools.json").write_text(json.dumps(claude_mcp), encoding="utf-8")
print("\n".join(f"FAIL: {p}" for p in problems) or f"both engines: Playwright {version}'s healer with its "
      f"{len(claude_mcp)} MCP tools: {', '.join(claude_mcp)}")
sys.exit(1 if problems else 0)
PY

# Nothing init-agents wrote reached the repository, and every staged file is kept out of git status.
changes="$(git -C "$repo" status --porcelain --untracked-files=all)"
[ -z "$changes" ] || fail "files reached the repository: $changes"

echo "== Playwright's test MCP server, as staged, runs the healer's loop"
# check_mcp.py returns only once every process the server started has ended, so that none of them still writes into
# the repository while the EXIT trap deletes it.
python3 "$here/check_mcp.py" "$repo" "$work/healer-tools.json" || fail "Playwright's test MCP server check failed"
echo "playwright healer: ok"
