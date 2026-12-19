#!/usr/bin/env bash
# check-workspace.sh — the workspace check before APP_ENV. A job that runs agents and then steps with the app's
# secrets (test-and-heal.yml's heal job, generate-tests.yml's generate job) records the workspace before its first
# agent step and checks it before the first step with APP_ENV, which stops the job if the agents changed a file in the
# workspace outside the test directory, results/ and PR_BODY.md. The agents may write more than their tools' rules
# suggest: the browser MCP server's `filename` options write anywhere inside the workspace, git-ignored places such as
# node_modules/.bin included, and a later test run, app start or platform script would run what they put there.
# The check covers only the workspace. Code an agent ran can still change files outside it, set variables for later
# steps through GITHUB_ENV or leave a process running, and the tests the agents write run with APP_ENV by design
# (README, Security: the known gap).
#
# Usage:  check-workspace.sh record   before the first agent step. Writes the SHA-256 of every file in the workspace
#                                     (git-ignored ones too: node_modules/, .agentic-qa/, .env, ...) to
#                                     $WORKSPACE_RECORD, outside the workspace, and to $GITHUB_OUTPUT the record's
#                                     digest (digest=) and this script's (script=), which the agents can't change.
#         check-workspace.sh check    before the first step with APP_ENV after the agents, with WORKSPACE_DIGEST set
#                                     to the record step's digest output. Deletes the untracked files in the scratch
#                                     paths, hashes the workspace again and fails, naming the paths, if any file was
#                                     added, changed or removed since the record. A record changed since then fails
#                                     the check too. The check step verifies this script against the record step's
#                                     script output before it runs it.
# Not compared:
#   - $TEST_DIR/, results/ and PR_BODY.md: what the agents are there to change;
#   - the scratch paths, for files git doesn't track: what test runs, the MCP servers and dev servers write while the
#     agents work (test-results/, playwright-report/, blob-report/, .playwright-mcp/, playwright/.auth/,
#     cypress/screenshots/, cypress/videos/, cypress/downloads/, target/, node_modules/.vite/, node_modules/.cache/,
#     .angular/cache/, .next/cache/) and SCRATCH_PATHS. `check` deletes them first, so nothing put there runs;
#   - .opencode/ and .git/opencode, which OpenCode writes itself, and .git/index and .git/objects/, which git status
#     and git diff rewrite. No step with APP_ENV runs anything from them.
#
# Environment:
#   TEST_DIR          test directory, relative to the repository root (default tests)
#   WORKSPACE_RECORD  the record (default $RUNNER_TEMP/workspace-record.json); keep it outside the workspace
#   WORKSPACE_DIGEST  check: the digest the record step wrote to its output
#   SCRATCH_PATHS     record: more scratch paths, comma- or newline-separated (the workflows' scratch_paths input)
# Exit code: 0; 1 when check finds a change; 2 for a usage error or a missing record.
set -euo pipefail

mode="${1:-}"
case "$mode" in
  record|check) ;;
  *) echo "usage: check-workspace.sh record|check" >&2; exit 2 ;;
esac
command -v python3 > /dev/null 2>&1 || { echo "check-workspace: python3 is required" >&2; exit 2; }
if [ "$mode" = record ]; then
  tracked="$(mktemp)"
  trap 'rm -f "$tracked"' EXIT
  git ls-files -z > "$tracked"   # before any agent ran: git and its config can still be trusted
else
  tracked=""
fi

# -I: no module from the workspace, the current folder, can stand in for one of Python's own.
python3 -I - "$mode" "$tracked" "$(sha256sum "${BASH_SOURCE[0]}" | cut -d ' ' -f 1)" <<'PY'
import hashlib
import json
import os
import stat
import sys
from pathlib import Path

mode, tracked_file, script_digest = sys.argv[1:4]
test_dir = (os.environ.get("TEST_DIR") or "tests").strip().strip("/") or "."
record_path = Path(os.environ.get("WORKSPACE_RECORD")
                   or Path(os.environ.get("RUNNER_TEMP") or "/tmp") / "workspace-record.json")
SCRATCH = ["test-results", "playwright-report", "blob-report", ".playwright-mcp", "playwright/.auth",
           "cypress/screenshots", "cypress/videos", "cypress/downloads", "target", "node_modules/.vite",
           "node_modules/.cache", ".angular/cache", ".next/cache"]
ENGINE = [".opencode", ".git/opencode"]


def say(text):
    print(f"check-workspace: {text}", flush=True)


def clean(path):
    return path.strip().strip("/").replace("\\", "/")


def under(path, prefixes):
    return any(prefix == "." or path == prefix or path.startswith(prefix + "/") for prefix in prefixes)


def git_internal(path):
    """.git/index and .git/objects/ of any repository in the workspace."""
    parts = path.split("/")
    return any(part == ".git" and (parts[n + 1] == "objects" or (parts[n + 1] == "index" and n + 2 == len(parts)))
               for n, part in enumerate(parts[:-1]))


def entry(path):
    """What a path holds: a symlink's target, a file's mode and SHA-256, or the kind of a special file."""
    info = os.lstat(path)
    if stat.S_ISLNK(info.st_mode):
        return "link " + os.readlink(path)
    if stat.S_ISREG(info.st_mode):
        digest = hashlib.sha256()
        with open(path, "rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                digest.update(chunk)
        return f"file {stat.S_IMODE(info.st_mode):o} {digest.hexdigest()}"
    return f"special {stat.S_IFMT(info.st_mode):o}"


def walk(allowed, scratch, tracked):
    """Every path of the workspace that is compared, with what it holds. Symlinks are recorded, never followed."""
    entries = {}
    for folder, dirs, files in os.walk(".", followlinks=False):
        base = os.path.relpath(folder, ".").replace(os.sep, "/")
        base = "" if base == "." else base
        kept = []
        for name in sorted(dirs):
            rel = f"{base}/{name}" if base else name
            if under(rel, allowed) or under(rel, ENGINE) or git_internal(rel + "/-"):
                continue
            if os.path.islink(os.path.join(folder, name)):   # a link to a folder: the link, not what it points to
                if not (under(rel, scratch) and rel not in tracked):
                    entries[rel] = entry(os.path.join(folder, name))
                continue
            kept.append(name)
        dirs[:] = kept
        for name in files:
            rel = f"{base}/{name}" if base else name
            if under(rel, allowed) or under(rel, ENGINE) or git_internal(rel):
                continue
            if under(rel, scratch) and rel not in tracked:
                continue
            entries[rel] = entry(os.path.join(folder, name))
    return entries


def canonical(record):
    return json.dumps(record, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


allowed = [test_dir, "results", "PR_BODY.md"]
if mode == "record":
    extra = [clean(p) for p in os.environ.get("SCRATCH_PATHS", "").replace(",", "\n").splitlines() if clean(p)]
    scratch = SCRATCH + [p for p in extra if p not in SCRATCH]
    with open(tracked_file, "rb") as fh:
        tracked = sorted(p.decode("utf-8", "surrogateescape") for p in fh.read().split(b"\0") if p)
    record = {"allowed": allowed, "scratch": scratch, "tracked": tracked,
              "entries": walk(allowed, scratch, set(tracked))}
    text = canonical(record)
    record_path.parent.mkdir(parents=True, exist_ok=True)
    record_path.write_text(text, encoding="utf-8")
    digest = hashlib.sha256(text.encode("utf-8")).hexdigest()
    lines = [f"digest={digest}", f"script={script_digest}"]
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + "\n")
    say(f"recorded {len(record['entries'])} files outside {', '.join(p + '/' if p != 'PR_BODY.md' else p for p in allowed)} "
        f"and the scratch paths ({', '.join(scratch)}); " + "; ".join(lines))
    sys.exit(0)

expected = os.environ.get("WORKSPACE_DIGEST", "").strip()
if not expected:
    say("WORKSPACE_DIGEST is empty: set it to the digest the record step wrote to its output")
    sys.exit(2)
try:
    text = record_path.read_text(encoding="utf-8")
except OSError as exc:
    print(f"::error title=Workspace check::The workspace record {record_path} is gone ({exc.strerror}), so the "
          "workspace can't be checked before the steps with APP_ENV.", flush=True)
    sys.exit(1)
if hashlib.sha256(text.encode("utf-8")).hexdigest() != expected:
    print(f"::error title=Workspace check::The workspace record {record_path} changed after the record step, so the "
          "workspace can't be checked before the steps with APP_ENV.", flush=True)
    sys.exit(1)
record = json.loads(text)
allowed, scratch, tracked = record["allowed"], record["scratch"], set(record["tracked"])
# The scratch paths' untracked files go, whoever wrote them: nothing put there runs with APP_ENV.
deleted = 0
for prefix in scratch:
    if not os.path.lexists(prefix):
        continue
    if os.path.islink(prefix) or not os.path.isdir(prefix):
        if prefix not in tracked:
            os.unlink(prefix)
            deleted += 1
        continue
    for folder, dirs, files in os.walk(prefix, followlinks=False):
        for name in list(dirs):
            path = os.path.join(folder, name)
            if os.path.islink(path) and path.replace(os.sep, "/") not in tracked:
                os.unlink(path)
                dirs.remove(name)
                deleted += 1
        for name in files:
            path = os.path.join(folder, name)
            if path.replace(os.sep, "/") not in tracked:
                os.unlink(path)
                deleted += 1
before, now = record["entries"], walk(allowed, scratch, tracked)
added = sorted(set(now) - set(before))
removed = sorted(set(before) - set(now))
changed = sorted(path for path in set(now) & set(before) if now[path] != before[path])
if added or removed or changed:
    listed = ([f"added {p}" for p in added] + [f"changed {p}" for p in changed] + [f"removed {p}" for p in removed])
    print(f"::error title=Workspace check::Files outside {allowed[0]}/, results/ and PR_BODY.md changed while the "
          f"agents ran: {'; '.join(listed[:20])}{f'; and {len(listed) - 20} more' if len(listed) > 20 else ''}. "
          "The steps with APP_ENV would run them, so the job stops here. If the app or the tests write these files "
          "themselves, list their folders in the scratch_paths input.", flush=True)
    for line in listed:
        say(line)
    sys.exit(1)
say(f"{len(now)} files outside {allowed[0]}/, results/ and PR_BODY.md are as recorded before the agents"
    + (f"; deleted {deleted} files in the scratch paths" if deleted else ""))
PY
