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
#   4. generator: playwright: for claude and opencode, stage-agents.sh with GENERATOR=playwright stages Playwright's
#      planner and generator in place of the platform's, without browser_run_code_unsafe and without the platform's
#      rules (opencode: an empty AGENTS.md), with their provenance, and again no file of init-agents in the repository.
#      Between scripts/playwright-agent-files.sh record and check, check_mcp.py runs their tools: the setup tools
#      create the seed test tests/seed.spec.ts, the plan goes to results/plan.md, a test into tests/, and one outside
#      testDir is refused. The check must then remove the seed test and pass, and fail once a plan sits in specs/.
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

# A fresh staging: none of the agents staged for the healer, the platform's planner and generator among them.
rm -rf "$repo/.claude" "$repo/.opencode" "$repo/.mcp.json" "$repo/opencode.json" "$repo/AGENTS.md"
for engine in claude opencode; do
  echo "== stage-agents.sh, ENGINE=$engine GENERATOR=playwright"
  (cd "$repo" && ENGINE="$engine" FRAMEWORK=playwright PLATFORM_DIR="$root" TEST_DIR=tests GENERATOR=playwright \
    GENERATOR_PROVENANCE="$work/generator-$engine.json" TMPDIR="$work/tmp" bash "$root/scripts/stage-agents.sh") \
    || fail "stage-agents.sh with GENERATOR=playwright failed for $engine"
  echo "Provenance ($engine):"
  cat "$work/generator-$engine.json"
done

echo "== the staged planner and generator"
python3 - "$repo" "$work" <<'PY' || fail "the staged planner and generator or their provenance are not as expected"
import hashlib
import json
import pathlib
import re
import sys

repo, work = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
problems = []
UNSAFE = "browser_run_code_unsafe"


def expect(condition, message):
    if not condition:
        problems.append(message)


version = json.loads((repo / "node_modules/@playwright/test/package.json").read_text(encoding="utf-8"))["version"]
wanted = set()
for role in ("planner", "generator"):
    claude = (repo / f".claude/agents/playwright-test-{role}.md").read_text(encoding="utf-8")
    head = claude.split("\n---\n", 1)[0]
    print(f"Claude Code: .claude/agents/playwright-test-{role}.md, front matter:\n{head}\n---")
    tools = [tool.strip() for tool in re.search(r"^tools:(.*)$", head, re.M).group(1).split(",")]
    mcp = sorted(tool.split("__", 2)[2] for tool in tools if tool.startswith("mcp__playwright-test__"))
    expect(mcp and len(mcp) == len([t for t in tools if t.startswith("mcp__")]),
           f"the Claude Code {role}'s MCP tools are not all playwright-test's: {tools}")
    expect(UNSAFE not in mcp, f"the Claude Code {role} still lists {UNSAFE}")
    expect(f"{role}_" in " ".join(mcp), f"the Claude Code {role} lacks its own {role}_* tools: {mcp}")
    expect(not re.search(r"^model:", head, re.M), f"the Claude Code {role} still names a model")
    opencode = (repo / f".opencode/agents/playwright-test-{role}.md").read_text(encoding="utf-8")
    print(f"OpenCode: .opencode/agents/playwright-test-{role}.md, front matter:\n" + opencode.split("\n---\n", 1)[0]
          + "\n---")
    allowed = sorted(re.findall(r'^\s+"playwright-test_([A-Za-z0-9_-]+)": allow$', opencode, re.M))
    expect(allowed == mcp, f"the engines' {role}s get different MCP tools: {mcp} vs {allowed}")
    expect("Agentic QA Platform: shared agent rules" not in claude + opencode, f"the {role} holds AGENT-RULES.md")
    wanted |= set(mcp)
    for engine in ("claude", "opencode"):
        record = json.loads((work / f"generator-{engine}.json").read_text(encoding="utf-8"))["agents"][role]
        staged = repo / record["file"]
        expect(record.get("sha256") == hashlib.sha256(staged.read_bytes()).hexdigest(),
               f"{engine} {role} provenance: the staged file's hash differs")
        expect(record.get("withheld") == ([UNSAFE] if role == "planner" else []),
               f"{engine} {role} provenance: withheld {record.get('withheld')}")
for path in (".claude/agents/planner.md", ".claude/agents/generator.md", ".opencode/agents/planner.md",
             ".opencode/agents/generator.md"):
    expect(not (repo / path).exists(), f"the platform's agent was staged too: {path}")
expect((repo / "AGENTS.md").read_text(encoding="utf-8") == "", "AGENTS.md isn't empty")
for engine in ("claude", "opencode"):
    provenance = json.loads((work / f"generator-{engine}.json").read_text(encoding="utf-8"))
    pw = provenance.get("playwright") or {}
    expect(provenance.get("generator") == "playwright" and provenance.get("rules") == "none"
           and pw.get("version") == version and pw.get("command") == f"playwright init-agents --loop={engine}",
           f"{engine} provenance: {provenance}")
    expect(len(pw.get("files") or {}) == 3 and all(re.fullmatch(r"[0-9a-f]{64}", h) for h in pw["files"].values()),
           f"{engine} provenance files: {pw.get('files')}")
(work / "generator-tools.json").write_text(json.dumps(sorted(wanted)), encoding="utf-8")
print("\n".join(f"FAIL: {p}" for p in problems) or f"both engines: Playwright {version}'s planner and generator, "
      f"{len(wanted)} MCP tools between them, without {UNSAFE} and the platform's rules")
sys.exit(1 if problems else 0)
PY

changes="$(git -C "$repo" status --porcelain --untracked-files=all)"
[ -z "$changes" ] || fail "files reached the repository: $changes"

echo "== their tools on Playwright's test MCP server, and what they leave in the repository"
files() {  # files record|check: scripts/playwright-agent-files.sh in the repository, as the generate job runs it
  (cd "$repo" && TEST_DIR=tests PLAYWRIGHT_FILES_STATE="$work/agent-files.json" bash "$root/scripts/playwright-agent-files.sh" "$1")
}
files record || fail "playwright-agent-files.sh record failed"
python3 "$here/check_mcp.py" "$repo" "$work/generator-tools.json" generator \
  || fail "Playwright's test MCP server check failed for the planner and generator"
files check || fail "playwright-agent-files.sh check failed after the planner's and generator's tools"
[ ! -e "$repo/tests/seed.spec.ts" ] || fail "the seed test the setup tools created is still there"
if [ ! -f "$repo/results/plan.md" ] || [ ! -f "$repo/tests/generated/shows-the-log-in-button.spec.ts" ]; then
  fail "the plan or the generated test is missing"
fi
mkdir -p "$repo/specs"
echo "# A plan saved outside the test directory" > "$repo/specs/plan.md"
if files check > "$work/agent-files.log" 2>&1; then
  fail "a plan in specs/ passed the check"
fi
grep -qF "outside the test directory (tests/): specs/plan.md" "$work/agent-files.log" \
  || fail "the check didn't name specs/plan.md: $(cat "$work/agent-files.log")"
echo "playwright planner and generator: ok"
