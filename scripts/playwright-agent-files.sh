#!/usr/bin/env bash
# playwright-agent-files.sh — generate-tests.yml with generator: playwright: what Playwright's planner and generator
# leave in the repository. They have no file tools of the engine; they write through tools of Playwright's test MCP
# server, from the server's process, where the engine's edit rules don't reach:
#   planner_save_plan                      the plan, anywhere inside the repository (the task asks for results/plan.md)
#   generator_write_test                   the tests, inside the Playwright config's testDir
#   planner_setup_page, generator_setup_page  a seed test, <testDir>/seed.spec.ts, when the project has no seed file
#
# Usage:  playwright-agent-files.sh record   before the planner: what git status shows, each path with the SHA-256 of
#                                            its content, and whether $TEST_DIR/seed.spec.ts exists
#         playwright-agent-files.sh check    after the generator:
#           - deletes $TEST_DIR/seed.spec.ts if it wasn't there at `record` and git doesn't track it: the empty seed
#             test the setup tools created, so it is neither run nor committed;
#           - lists what the agents wrote into $TEST_DIR, and fails if anything outside it changed since `record`, by
#             what git status shows: new, changed or deleted files. Ignored files (results/, test-results/, the
#             staged agents) aren't checked, as in anti-cheat.sh.
# Environment:
#   TEST_DIR                test directory, relative to the repository root (default tests)
#   PLAYWRIGHT_FILES_STATE  where `record` keeps its state (default $RUNNER_TEMP/playwright-agent-files.json, outside
#                           the repository)
# Exit code: 0; 1 when `check` finds a change outside $TEST_DIR; 2 for a usage error or a missing state.
set -euo pipefail

mode="${1:-}"
case "$mode" in
  record|check) ;;
  *) echo "usage: playwright-agent-files.sh record|check" >&2; exit 2 ;;
esac
command -v python3 > /dev/null 2>&1 || { echo "playwright-agent-files: python3 is required" >&2; exit 2; }

python3 - "$mode" <<'PY'
import hashlib
import json
import os
import pathlib
import subprocess
import sys

mode = sys.argv[1]
test_dir = (os.environ.get("TEST_DIR") or "tests").strip().strip("/") or "."
state_path = pathlib.Path(os.environ.get("PLAYWRIGHT_FILES_STATE")
                          or pathlib.Path(os.environ.get("RUNNER_TEMP") or "/tmp") / "playwright-agent-files.json")
seed = "seed.spec.ts" if test_dir == "." else f"{test_dir}/seed.spec.ts"   # where the setup tools create one


def say(text):
    print(f"playwright-agent-files: {text}", flush=True)


def status():
    """What git status shows: each path with the SHA-256 of its content, or "deleted"."""
    out = subprocess.run(["git", "status", "--porcelain=v1", "-z", "--untracked-files=all", "--no-renames"],
                         capture_output=True, check=True).stdout
    entries = {}
    for item in out.split(b"\0"):
        if len(item) > 3:
            path = item[3:].decode("utf-8", "surrogateescape")
            file = pathlib.Path(path)
            entries[path] = hashlib.sha256(file.read_bytes()).hexdigest() if file.is_file() else "deleted"
    return entries


def inside(path):
    return test_dir == "." or path.startswith(test_dir + "/")


if mode == "record":
    state = {"test_dir": test_dir, "status": status(), "seed": os.path.lexists(seed)}
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(json.dumps(state, indent=1) + "\n", encoding="utf-8")
    say(f"recorded {len(state['status'])} changed paths before Playwright's agents; {seed} "
        f"{'exists' if state['seed'] else 'does not exist'}")
    sys.exit(0)

if not state_path.is_file():
    say(f"no state at {state_path}: run `playwright-agent-files.sh record` before the agents")
    sys.exit(2)
state = json.loads(state_path.read_text(encoding="utf-8"))
if state.get("test_dir") != test_dir:
    say(f"TEST_DIR is {test_dir}, but `record` ran with {state.get('test_dir')}")
    sys.exit(2)

tracked = subprocess.run(["git", "ls-files", "--error-unmatch", "--", seed], capture_output=True).returncode == 0
if os.path.isfile(seed) and not state["seed"] and not tracked:
    os.remove(seed)
    say(f"removed {seed}: the seed test Playwright's setup tools created, an empty test, so it is neither run nor "
        "committed")

before, now = state["status"], status()
changed = sorted(path for path, digest in now.items() if before.get(path) != digest)
wrote = [path for path in changed if inside(path)]
outside = [path for path in changed if not inside(path)]
say(f"Playwright's agents wrote {len(wrote)} file{'' if len(wrote) == 1 else 's'} in {test_dir}/"
    + "".join(f"\n  {path}" for path in wrote))
if outside:
    listed = ", ".join(outside)
    print(f"::error::Playwright's planner and generator changed files outside the test directory ({test_dir}/): "
          f"{listed}. Their MCP tools write from the test server's process, where the engine's edit rules don't "
          "reach, so this check stops the job. If the tests went to the Playwright config's testDir, set test_dir to "
          "that folder.", flush=True)
    sys.exit(1)
PY
