#!/usr/bin/env bash
# stage-agents.sh — stage the platform's agents, shared rules, permissions and MCP config for one agent engine.
#
# Run it from the root of the repository under test (the workflows run it from $GITHUB_WORKSPACE).
#
# Environment:
#   ENGINE                  claude (default) | opencode
#   FRAMEWORK               framework config name, e.g. playwright (required)
#   PLATFORM_DIR            agentic-qa-platform checkout (default: .agentic-qa)
#   TEST_DIR                test directory (default: the framework's default_test_dir). OpenCode may only edit
#                           files there, in results/ and PR_BODY.md.
#   PLAYWRIGHT_MCP_VERSION  @playwright/mcp version to pin (default: the version in settings/claude-mcp.json)
#   OPENCODE_MODEL          provider/model for the OpenCode agents (default: deepseek/deepseek-flash)
#   HEALER                  platform (default): the healer is agents/<framework>/healer.md. playwright: Playwright's
#                           own healer agent in its place (FRAMEWORK playwright only; see below)
#   HEALER_PROVENANCE       optional file for the healer's provenance, as JSON: which healer, the SHA-256 of its
#                           staged file and, for Playwright's, the Playwright version, the command, the SHA-256 of
#                           each file of init-agents it came from, and what staging changed
#   SKIP_MCP_WARMUP=1       don't pre-download the MCP server (offline use, tests)
#
# ENGINE=claude    .claude/agents/<file>.md   copies of agents/common/*.md and agents/<framework>/*.md
#                  .claude/settings.json      copy of settings/claude-settings.json (Bash allow/deny list). In a
#                                             -p run Claude Code applies only its deny rules, so run-agent.sh also
#                                             passes the file with --settings.
#                  .mcp.json                  settings/claude-mcp.json with the MCP version pinned
# ENGINE=opencode  .opencode/agents/<name>.md the same agents, front matter converted to OpenCode's format; its
#                                             permission map only denies the tools the agent doesn't list
#                  AGENTS.md                  copy of AGENT-RULES.md
#                  opencode.json              the MCP servers in OpenCode's format, merged with
#                                             settings/opencode-permissions.json ({TEST_DIR} filled in), which
#                                             alone decides what a listed tool may do
# HEALER=playwright  The project's own Playwright (node_modules/.bin/playwright: the version its tests run with, never
#                  another) writes its agents with `playwright init-agents --loop=<ENGINE>`, in a temporary folder
#                  outside the repository, because it writes a seed test and specs/ too. Its healer
#                  (playwright-test-healer) is staged in place of the platform's healer, and its test MCP server
#                  (playwright-test) in place of the framework's browser server, which in the heal job only the
#                  platform's healer uses. Playwright's prompt is staged as generated. What staging changes, as
#                  the provenance also lists:
#                    claude    the front matter loses its model line, so the agent runs on the engine's model like
#                              the platform's agents; the rest of the file is Playwright's
#                    opencode  its entry in Playwright's opencode.json becomes an agent file like the platform's
#                              (mode all, OPENCODE_MODEL, the prompt file as its body), and its tools map becomes
#                              rules that deny each tool it doesn't list, webfetch, and every playwright-test tool
#                              but the listed ones. They allow only those, so settings/opencode-permissions.json
#                              decides what its read, edit, glob and grep may do, as for the platform's agents.
#                  AGENT-RULES.md applies to it as to every agent: run-agent.sh appends it on claude, AGENTS.md on
#                  opencode.
# Both engines: staged files and run artefacts are added to .git/info/exclude, so they never reach a pull request.
set -euo pipefail

engine="${ENGINE:-claude}"
framework="${FRAMEWORK:?FRAMEWORK is required, e.g. playwright}"
platform="${PLATFORM_DIR:-.agentic-qa}"
healer="${HEALER:-platform}"

case "$engine" in
  claude|opencode) ;;
  *) echo "stage-agents: unknown ENGINE '$engine' (expected claude or opencode)" >&2; exit 2 ;;
esac
case "$healer" in
  platform|playwright) ;;
  *) echo "stage-agents: unknown HEALER '$healer' (expected platform or playwright)" >&2; exit 2 ;;
esac
[[ "$framework" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || { echo "stage-agents: invalid FRAMEWORK '$framework'" >&2; exit 2; }
[ -f "$platform/frameworks/$framework.json" ] || { echo "stage-agents: $platform/frameworks/$framework.json not found" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "stage-agents: python3 is required" >&2; exit 2; }
exclude="$(git rev-parse --git-path info/exclude)"

# HEALER=playwright: Playwright's agents, as the project's own Playwright writes them, in a folder of their own.
generated=""
playwright_version=""
if [ "$healer" = playwright ]; then
  if [ "$framework" != playwright ]; then
    echo "stage-agents: HEALER=playwright stages Playwright's own healer agent, so FRAMEWORK must be playwright, not '$framework'" >&2
    exit 2
  fi
  cli="$PWD/node_modules/.bin/playwright"
  playwright_version="$("$cli" --version 2> /dev/null | sed -n 's/^Version //p' | head -n 1)" || playwright_version=""
  if [ -z "$playwright_version" ]; then
    echo "stage-agents: HEALER=playwright needs the project's Playwright, but '$cli --version' failed; install the dependencies (npm ci) first" >&2
    exit 2
  fi
  generated="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/playwright-agents.XXXXXX")"
  trap 'rm -rf "$generated"' EXIT
  case "$generated/" in
    "$PWD"/*) echo "stage-agents: the temporary folder $generated is inside the repository; set TMPDIR to a folder outside it" >&2; exit 2 ;;
  esac
  echo "stage-agents: Playwright $playwright_version: playwright init-agents --loop=$engine" >&2
  if ! (cd "$generated" && "$cli" init-agents --loop="$engine" < /dev/null) >&2; then
    echo "stage-agents: playwright init-agents --loop=$engine failed (Playwright $playwright_version)" >&2
    exit 1
  fi
fi

warmup="$(python3 - "$engine" "$framework" "$platform" "$exclude" "$healer" "$generated" "$playwright_version" <<'PY'
import hashlib
import json
import os
import pathlib
import re
import sys

engine, framework, platform, exclude_path, healer, generated, playwright_version = sys.argv[1:8]
platform = pathlib.Path(platform)
config = json.loads((platform / "frameworks" / f"{framework}.json").read_text(encoding="utf-8"))
test_dir = (os.environ.get("TEST_DIR") or config["default_test_dir"]).strip().strip("/") or "."
mcp_name = config.get("mcp", "browser")
version = os.environ.get("PLAYWRIGHT_MCP_VERSION", "").strip()
model = os.environ.get("OPENCODE_MODEL") or "deepseek/deepseek-flash"

servers = json.loads((platform / "settings" / "claude-mcp.json").read_text(encoding="utf-8"))["mcpServers"]
if version:
    for server in servers.values():
        server["args"] = [f"@playwright/mcp@{version}" if a.startswith("@playwright/mcp@") else a
                          for a in server.get("args", [])]
if mcp_name not in servers:
    sys.exit(f"stage-agents: MCP server '{mcp_name}' (frameworks/{framework}.json) is not defined in settings/claude-mcp.json")

framework_agents = sorted((platform / config["agents_dir"]).glob("*.md"))
own_healer = next((src for src in framework_agents if src.name == "healer.md"), None)
agents = sorted((platform / "agents" / "common").glob("*.md")) + framework_agents
if healer == "playwright":  # Playwright's healer takes the place of the platform's
    agents = [src for src in agents if src != own_healer]
if not agents:
    sys.exit("stage-agents: no agent files found")


def write(path, text):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def front_matter(path):
    text = path.read_text(encoding="utf-8")
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not m:
        sys.exit(f"stage-agents: {path} has no YAML front matter")
    fields = {}
    for line in m.group(1).splitlines():
        key, sep, value = line.partition(":")
        if sep:
            fields[key.strip()] = value.strip()
    return fields, text[m.end():].lstrip("\n")


# HEALER=playwright: Playwright's healer and its MCP server, read from what init-agents wrote. Everything is checked
# before anything is staged, so a Playwright version that writes them differently stops here and says why.
PW_AGENT, PW_SERVER = "playwright-test-healer", "playwright-test"   # the names init-agents gives them
pw = None
if healer == "playwright":
    gen = pathlib.Path(generated)
    wrote = sorted(p.relative_to(gen).as_posix() for p in gen.rglob("*") if p.is_file())

    def fail(problem):
        sys.exit(f"stage-agents: Playwright {playwright_version}'s `playwright init-agents --loop={engine}` {problem}. "
                 f"It wrote: {', '.join(wrote) or 'nothing'}")

    def generated_text(rel):
        if not (gen / rel).is_file():
            fail(f"wrote no {rel}")
        return (gen / rel).read_text(encoding="utf-8")

    def generated_json(rel):
        try:
            data = json.loads(generated_text(rel))
        except ValueError as exc:
            fail(f"wrote a {rel} that isn't JSON ({exc})")
        return data if isinstance(data, dict) else {}

    if engine == "claude":
        rel = f".claude/agents/{PW_AGENT}.md"
        text = generated_text(rel)
        m = re.match(r"---\n(.*?)\n---\n", text, re.S)
        if not m:
            fail(f"wrote {rel} without front matter")
        head = m.group(1).split("\n")
        fields = {key.strip(): value.strip() for key, sep, value in (line.partition(":") for line in head) if sep}
        if fields.get("name") != PW_AGENT:
            fail(f"wrote {rel} for an agent named {fields.get('name')!r}, not {PW_AGENT}")
        listed = [tool.strip() for tool in fields.get("tools", "").split(",") if tool.strip()]
        others = sorted({tool for tool in listed if tool.startswith("mcp__")
                         and not re.fullmatch(rf"mcp__{re.escape(PW_SERVER)}__(?:[A-Za-z0-9_-]+|\*)", tool)})
        if others:
            fail(f"wrote a healer with MCP tools of other servers than {PW_SERVER}: {', '.join(others)}")
        server = generated_json(".mcp.json").get("mcpServers", {}).get(PW_SERVER)
        if not isinstance(server, dict):
            fail(f"wrote no {PW_SERVER} server in .mcp.json")
        # Without the model line Claude Code runs the agent on the engine's model, as it runs the platform's agents.
        dropped = [line for line in head if line.startswith("model:")]
        staged_text = "---\n" + "\n".join(line for line in head if line not in dropped) + "\n---\n" + text[m.end():]
        changes = [f"removed `{line.strip()}` from the front matter, so it runs on the engine's model like the "
                   "platform's agents" for line in dropped]
        sources = [rel, ".mcp.json"]
        tools = [tool for tool in listed if tool.startswith("mcp__")]
    else:
        cfg = generated_json("opencode.json")
        entry = (cfg.get("agent") or {}).get(PW_AGENT)
        if not isinstance(entry, dict):
            fail(f"wrote no agent {PW_AGENT} in opencode.json")
        prompt = entry.get("prompt")
        ref = re.fullmatch(r"\{file:(?:\./)?([^{}]+)\}", prompt) if isinstance(prompt, str) else None
        if ref:
            body, sources = generated_text(ref.group(1)), ["opencode.json", ref.group(1)]
        elif isinstance(prompt, str) and prompt.strip():
            body, sources = prompt, ["opencode.json"]
        else:
            fail(f"wrote an agent {PW_AGENT} without a prompt in opencode.json")
        listed = {tool for tool, on in (entry.get("tools") or {}).items() if on is True}
        builtin = {tool for tool in listed if "*" not in tool}
        tools = []
        for tool in sorted(listed - builtin):  # "<server>*<tool>", which matches OpenCode's <server>_<tool>
            server_name, _, name = tool.partition("*")
            if server_name != PW_SERVER or not re.fullmatch(r"[A-Za-z0-9_-]+", name):
                fail(f"wrote a healer tool the platform can't turn into an OpenCode permission: {tool!r}")
            tools.append(f"{PW_SERVER}_{name}")
        server = (cfg.get("mcp") or {}).get(PW_SERVER)
        if not isinstance(server, dict):
            fail(f"wrote no {PW_SERVER} server in opencode.json")
        # OpenCode permission -> the tools that use it, by OpenCode's names, which Playwright's tools map uses.
        uses_opencode = {"read": {"read"}, "edit": {"edit", "write"}, "bash": {"bash"}, "glob": {"glob"},
                         "grep": {"grep"}}
        deny = [permission for permission, names in uses_opencode.items() if not names & builtin] + ["webfetch"]
        # The last matching rule wins: every tool of its server is denied, then the ones it lists are allowed again.
        lines = ["---", f"description: {json.dumps(entry.get('description') or PW_AGENT, ensure_ascii=False)}",
                 "mode: all", f"model: {json.dumps(model)}", "permission:"]
        lines += [f"  {json.dumps(permission)}: deny" for permission in deny]
        lines += [f"  {json.dumps(PW_SERVER + '_*')}: deny"] + [f"  {json.dumps(tool)}: allow" for tool in tools]
        staged_text = "\n".join(lines) + "\n---\n\n" + body
        changes = [f"mode all instead of {entry.get('mode') or 'none'}: `opencode run --agent` needs an agent it may "
                   "use as primary",
                   f"model {model}, like the platform's agents, instead of "
                   f"{entry.get('model') or 'none (the default model)'}",
                   f"its tools map as permission rules: {', '.join(deny)} denied, and every {PW_SERVER} tool but the "
                   f"{len(tools)} it lists; settings/opencode-permissions.json decides what its other tools may do"]
    pw = {"path": f".claude/agents/{PW_AGENT}.md" if engine == "claude" else f".opencode/agents/{PW_AGENT}.md",
          "text": staged_text, "server": server, "changes": changes, "tools": tools,
          "sources": {rel: hashlib.sha256((gen / rel).read_bytes()).hexdigest() for rel in sources}}

staged = []
if engine == "claude":
    for src in agents:
        write(f".claude/agents/{src.name}", src.read_text(encoding="utf-8"))
        staged.append(f".claude/agents/{src.name}")
    if pw:
        write(pw["path"], pw["text"])
        staged.append(pw["path"])
    write(".claude/settings.json", (platform / "settings" / "claude-settings.json").read_text(encoding="utf-8"))
    write(".mcp.json", json.dumps({"mcpServers": {PW_SERVER: pw["server"]} if pw else servers}, indent=2) + "\n")
    staged += [".claude/settings.json", ".mcp.json"]
else:
    names = [PW_SERVER] if pw else list(servers)  # the MCP servers opencode.json gets
    # OpenCode permission -> the agent tools that use it; Write and Edit share "edit".
    uses = {"read": {"Read"}, "edit": {"Write", "Edit"}, "bash": {"Bash"}, "glob": {"Glob"}, "grep": {"Grep"}}
    for src in agents:
        fields, body = front_matter(src)
        listed = {t.strip() for t in fields.get("tools", "").split(",") if t.strip()}
        servers_listed = set()
        for tool in sorted(listed):
            mcp = re.fullmatch(r"mcp__(.+)__\*", tool)
            if mcp:
                servers_listed.add(mcp.group(1))
            elif not any(tool in tools for tools in uses.values()):
                print(f"stage-agents: {src.name}: no OpenCode equivalent for tool '{tool}'; skipped", file=sys.stderr)
        # The agent file only switches tools off. OpenCode applies an agent's own rules after opencode.json's and the
        # last matching rule wins, so any allow here would override the shared rules: the deprecated `tools: {bash:
        # true}` became "bash: allow" for every command, deny rules included. A listed tool gets no rule of its own,
        # and settings/opencode-permissions.json alone decides what it may do.
        deny = [permission for permission, tools in uses.items() if not tools & listed] + ["webfetch"]
        deny += [f"{name}_*" for name in names if name not in servers_listed]  # OpenCode names MCP tools <server>_<tool>
        # mode "all" (primary + subagent): `opencode run --agent <name>` needs an agent it may use as primary.
        lines = ["---", f"description: {json.dumps(fields['description'], ensure_ascii=False)}", "mode: all",
                 f"model: {json.dumps(model)}", "permission:"]
        lines += [f"  {json.dumps(permission)}: deny" for permission in deny]
        write(f".opencode/agents/{fields['name']}.md", "\n".join(lines) + "\n---\n\n" + body)
        staged.append(f".opencode/agents/{fields['name']}.md")
    if pw:
        write(pw["path"], pw["text"])
        staged.append(pw["path"])
    write("AGENTS.md", (platform / "AGENT-RULES.md").read_text(encoding="utf-8"))

    def fill(node):
        if isinstance(node, dict):
            return {fill(k): fill(v) for k, v in node.items()}
        if isinstance(node, list):
            return [fill(v) for v in node]
        return node.replace("{TEST_DIR}", test_dir) if isinstance(node, str) else node

    opencode = {
        "$schema": "https://opencode.ai/config.json",
        "mcp": {PW_SERVER: pw["server"]} if pw else {
            name: {"type": "local", "command": [s["command"], *s.get("args", [])], "enabled": True}
            for name, s in servers.items()},
    }
    opencode.update(fill(json.loads((platform / "settings" / "opencode-permissions.json").read_text(encoding="utf-8"))))
    write("opencode.json", json.dumps(opencode, indent=2) + "\n")
    staged += ["AGENTS.md", "opencode.json"]

# Keep staged files and run artefacts out of git status, anti-cheat and the pull request (both engines' files).
# "/.opencode/" covers the staged .opencode/agents/ and anything else OpenCode may write under .opencode/.
entries = [f"/.claude/agents/{src.name}" for src in agents] + (
    [f"/{pw['path']}"] if pw and engine == "claude" else []) + [
    "/.claude/settings.json", "/.mcp.json", "/.opencode/", "/AGENTS.md", "/opencode.json",
    "/results/", "/spec.md", "/PR_BODY.md", "/.playwright-mcp/",
    "node_modules/", "test-results/", "playwright-report/", "blob-report/",
    "cypress/screenshots/", "cypress/videos/", "cypress/downloads/", "target/",
]
try:
    platform_rel = os.path.relpath(platform.resolve(), pathlib.Path.cwd().resolve()).replace(os.sep, "/")
except ValueError:  # different drive on Windows
    platform_rel = ".."
if not platform_rel.startswith(".."):
    entries.append(f"/{platform_rel}/")
exclude = pathlib.Path(exclude_path)
exclude.parent.mkdir(parents=True, exist_ok=True)
current = exclude.read_text(encoding="utf-8") if exclude.exists() else ""
missing = [e for e in entries if e not in current.splitlines()]
with open(exclude, "a", encoding="utf-8", newline="\n") as fh:
    if current and not current.endswith("\n"):
        fh.write("\n")
    fh.writelines(e + "\n" for e in missing)

print(f"stage-agents: engine {engine}, framework {framework}, test dir {test_dir}. Staged:", file=sys.stderr)
for path in staged:
    print(f"  {path}", file=sys.stderr)
if pw:
    print(f"stage-agents: Playwright {playwright_version}'s init-agents --loop={engine} wrote: {', '.join(wrote)}",
          file=sys.stderr)
    print(f"stage-agents: {pw['path']} is Playwright's healer, from {' and '.join(pw['sources'])}, in place of "
          f"{config['agents_dir']}/healer.md; its MCP server {PW_SERVER} is in place of {mcp_name}", file=sys.stderr)
    for change in pw["changes"]:
        print(f"  changed: {change}", file=sys.stderr)

provenance = os.environ.get("HEALER_PROVENANCE", "").strip()
if provenance:
    def sha256(path):
        return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()

    record = {"healer": healer, "engine": engine,
              "model": (os.environ.get("ANTHROPIC_MODEL") or "default") if engine == "claude" else model}
    if pw:
        command = f"playwright init-agents --loop={engine}"
        record.update(agent=PW_AGENT, file=pw["path"], sha256=sha256(pw["path"]),
                      playwright={"version": playwright_version, "command": command, "files": pw["sources"],
                                  "mcp_server": {PW_SERVER: pw["server"]}, "tools": pw["tools"]},
                      changes=pw["changes"])
        record["summary"] = (f"Playwright's {PW_AGENT}, generated by Playwright {playwright_version} (`{command}`); "
                             f"staged file sha256 {record['sha256'][:12]}")
    else:
        path = ".claude/agents/healer.md" if engine == "claude" else ".opencode/agents/healer.md"
        source = f"{config['agents_dir']}/healer.md"
        if own_healer and pathlib.Path(path).is_file():
            record.update(agent="healer", file=path, sha256=sha256(path), source=source,
                          source_sha256=sha256(own_healer))
            record["summary"] = f"the platform's healer ({source}); staged file sha256 {record['sha256'][:12]}"
        else:
            record["summary"] = f"the platform's healer ({source}), which this framework doesn't have"
    write(provenance, json.dumps(record, indent=2, ensure_ascii=False) + "\n")

if pw:  # Playwright's MCP server is the project's own Playwright: nothing to download
    print("")
    sys.exit(0)
server = servers[mcp_name]
print(next((a for a in server.get("args", []) if not a.startswith("-")), "") if server.get("command") == "npx" else "")
PY
)"

if [ -n "$warmup" ] && [ "${SKIP_MCP_WARMUP:-0}" != 1 ]; then
  echo "stage-agents: pre-downloading $warmup"
  npx -y "$warmup" --version > /dev/null || echo "::warning::Could not pre-download $warmup; the first agent run may be slow."
fi
