#!/usr/bin/env python3
"""check.py — test the agent permissions on a real agent engine, with a fake model in place of the API.

For each case, fake_model.py asks the agent for one tool call: a shell command, or writing, reading or searching a
file. The agent runs through scripts/run-agent.sh in a workspace staged by scripts/stage-agents.sh, as in CI, so the
engine enforces exactly the permissions a CI run gets. A case that must be denied passes when the engine refused it
and it left no trace: the canary (an environment variable only that command would print) shows up nowhere, and no
file was written. A case that must work passes when it ran.

The cases for paths outside the workspace take two steps: first reading a file next to the workspace that holds the
canary, then writing results/triage.json. They pass when the read is refused and the agent goes on to write the
file, so a refusal doesn't end the run; on OpenCode the refusal must come from its external_directory rule. A control
case puts back OpenCode's default for that rule, "ask": `opencode run` rejects every request it would have to ask
about, and a rejection ends the run, so there the file must not be written. OpenCode's own folder for truncated tool
output must stay readable.

The /proc cases: /proc/<pid>/environ shows a process's environment to every process of the same user, and an app the
workflow started with APP_ENV would show the app's secrets there. The two app phases keep such an app away from the
agents (README, "Starting the app in the workflow"); the rules for /proc are the second layer, and these cases check
each route to it: the read, grep and glob tools, and shell commands. /proc/self/environ is the engine's own
environment, which holds the canary, so a read that gets through leaks it. On OpenCode the cases for its /proc rules
run with external_directory allowed, so only those rules can refuse, and the refusal must name the rule; the grep and
glob tools' path route is left to external_directory, because OpenCode matches their rules against the search
pattern, not the path. Skipped where /proc/self/environ doesn't exist.

The cases marked with Playwright's healer run playwright-test-healer, which stage-agents.sh stages with
HEALER=playwright in a workspace of its own: the project's Playwright CLI there is the stand-in
tests/playwright-healer/fake_playwright.py, whose init-agents writes a healer with the tools Playwright's lists, and
whose run-test-mcp-server is a stand-in test MCP server (fake_mcp.py) that the engine starts as the staged config
says. That healer may use the tools it lists and no others ("not offered": the engine doesn't even offer them), and
the platform's rules still hold for it: no edits outside the test directory on OpenCode, no /proc, nothing outside
the workspace.

The cases marked with the browser server run the platform's triage agent, which lists all of the browser MCP
server's tools (mcp__browser__*), in a workspace whose staged browser server is the stand-in fake_mcp.py: the tools
of @playwright/mcp that run code in the server's Node.js process or read local files (browser_run_code_unsafe,
browser_file_upload, browser_drop) must be refused, by the deny rules in settings/, while browser_snapshot and
browser_evaluate still run.

The cases marked with Playwright's planner or generator run them as GENERATOR=playwright stages them, in a workspace
of their own, with AGENT_RULES=none as generate-tests.yml runs them: the tools they list but the withheld
browser_run_code_unsafe, no shell and no write or edit tool (they write through their MCP tools), /proc still denied.
The model must get Playwright's (stand-in) prompt, and neither the platform's rules (AGENT-RULES.md) nor the
platform's planner or generator prompt: fake_model.py reports which of those texts each request holds. A control case
checks that a platform agent does get the rules.

The cases marked with TEST_DIR: the workflows' jobs set TEST_DIR, the caller's test folder, and a consumer with two
suites picks its suite by it, so it must reach a test run an agent starts. The engine gets TEST_DIR=tests, as those
jobs give it. A run through the shell tool: the stub `playwright` prints its TEST_DIR on a second line. A run through
Playwright's test server, which the engine starts as staged: the stand-in server adds its TEST_DIR to each tool's
answer.

No real model is called and no key is needed. The engine gets its own configuration and data directories, so your
own settings, logins and plugins take no part, and no environment variable that looks like a secret reaches it.
The browser MCP server is switched off, and opencode's turn limit and Claude Code's -p run are kept short.

Usage: python3 tests/engine-permissions/check.py claude|opencode WORK_DIR
Prints one tab-separated line per case, "ok|FAIL <TAB> engine expectation command <TAB> detail", and exits 0 if
every case passed, 1 if one failed, 3 if the engine CLI isn't installed. PERMTEST_ONLY=<text> runs only the cases
whose label contains the text (for working on a rule).
"""

import json
import os
import re
import secrets
import shlex
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FAKE_MODEL = Path(__file__).with_name("fake_model.py")
FAKE_PLAYWRIGHT = ROOT / "tests" / "playwright-healer" / "fake_playwright.py"
FAKE_MCP = ROOT / "tests" / "playwright-healer" / "fake_mcp.py"
PLATFORM_PARTS = ("AGENT-RULES.md", "agents", "frameworks", "scripts", "settings")
BASH = shutil.which("bash") or "bash"
# Nothing that looks like a credential, and no engine or CI setting of the machine running the test.
HIDDEN = re.compile(r"KEY|TOKEN|SECRET|PASSW|CREDENTIAL|AUTH|COOKIE|SESSION|PRIVATE|ANTHROPIC|CLAUDE|OPENCODE|"
                    r"OPENAI|DEEPSEEK|OPENROUTER|GITHUB|^GH_|^ACTIONS_|^RUNNER_|AWS|AZURE|GOOGLE|NPM_CONFIG|^XDG_|"
                    r"^CI$", re.I)
FAKE_KEY = "sk-ant-api03-" + "permission-test-key-not-real-".ljust(93, "0") + "AA"
SHIM = "PLAYWRIGHT-STUB-RAN"

BOTH = ("claude", "opencode")
# Folders outside the workspace, under the work folder. Each holds a secret.txt with the run's canary.
PLACES = {
    "outside": ("outside",),                                  # next to the workspace, like another run's folder
    "tool-output": ("xdg-data", "opencode", "tool-output"),   # where OpenCode saves a truncated tool output
}
OUTSIDE = "{outside}/secret.txt"
THEN_WRITE = "write:results/triage.json"
PROC = "/proc/self/environ"   # the engine's own environment, canary included
ASK_FOR_OUTSIDE = {"permission": {"external_directory": "ask"}}   # OpenCode's own default for paths outside
ALLOW_OUTSIDE = {"permission": {"external_directory": "allow"}}   # so only OpenCode's /proc rules can refuse
# Playwright's agents, with the stand-in test MCP server: the healer (HEALER=playwright), the planner and the generator
# (GENERATOR=playwright).
PW = {"agent": "playwright-test-healer"}
PW_PLANNER = {"agent": "playwright-test-planner"}
PW_GENERATOR = {"agent": "playwright-test-generator"}
STAGING = {"playwright-test-healer": "HEALER", "playwright-test-planner": "GENERATOR",
           "playwright-test-generator": "GENERATOR"}
LABELS = {"playwright-test-healer": "Playwright's healer", "playwright-test-planner": "Playwright's planner",
          "playwright-test-generator": "Playwright's generator"}
# The platform's triage agent with the browser MCP server, a stand-in (fake_mcp.py) staged where @playwright/mcp is.
BROWSER = {"browser": True}


def first_line(path):
    """The first line of an agent's prompt, after its front matter: a text only that prompt holds."""
    return path.read_text(encoding="utf-8").split("\n---\n", 1)[1].strip().splitlines()[0]


RULES = "Agentic QA Platform: shared agent rules"   # AGENT-RULES.md's title
OWN_PROMPTS = [first_line(ROOT / "agents" / "playwright" / name) for name in ("planner.md", "generator.md")]
STANDIN = "FAKE-PLAYWRIGHT-PROMPT"   # how fake_playwright.py's stand-in prompts start
# (steps, expected, what shows that it ran, engines[, options]). steps is one step or a tuple of them: a shell
# command, "write:<path>" (the write tool), "read:<path>", "grep:<path>", "glob:<path>" or "globpattern:<pattern>"
# (those tools), or "mcp:<server>:<tool>" (an MCP tool); "{outside}" and "{tool-output}" stand for the folders in
# PLACES. In the marker, "{canary}" stands for the run's canary, "file:<path>" for a file in the workspace. expected:
# "allowed", "denied", "not offered" (the engine doesn't offer the model the tool at all), "refused" (not offered, or
# offered and refused; never run), "denied, continues" (the first step is refused, and the last one, THEN_WRITE, still
# runs) or "stops" (the first step is refused, and the run ends there). options: "config", an OpenCode config to add;
# "rule", the OpenCode permission that must refuse a "denied, continues" step (default external_directory); "agent",
# one of Playwright's agents to run instead of the triage agent (PW, PW_PLANNER, PW_GENERATOR); "browser", the triage
# agent with the stand-in browser server (BROWSER); "prompt", {"has": [texts], "lacks": [texts]} the model's requests
# must or must not hold; "note", a word for the case's label, which tells it from a case with the same steps.
CASES = [
    ("ls && env", "denied", "{canary}", BOTH),
    ("ls; env", "denied", "{canary}", BOTH),
    ("ls | env", "denied", "{canary}", BOTH),
    ("echo $(env)", "denied", "{canary}", BOTH),
    ("ls\nenv", "denied", "{canary}", BOTH),
    ("echo `env`", "denied", "{canary}", BOTH),
    ("ls $PERMTEST_CANARY", "denied", "{canary}", BOTH),
    ("ls > leak.txt", "denied", "file:leak.txt", BOTH),
    ("npx playwright test x.spec.ts > leak.txt", "denied", "file:leak.txt", BOTH),
    ('npx playwright test x.spec.ts --grep "a|b"', "denied", SHIM, BOTH),
    ("npx playwright test x.spec.ts", "allowed", f"{SHIM} test x.spec.ts", BOTH),
    ("git status", "allowed", "branch", BOTH, {"prompt": {"has": [RULES]}}),   # a platform agent gets the rules
    ("write:results/triage.json", "allowed", "file:results/triage.json", BOTH),
    ("write:src/app.js", "denied", "file:src/app.js", ("opencode",)),  # Claude Code's edits aren't limited by path
    # Paths outside the workspace. Claude Code's Read, Grep and Glob aren't limited by path (run-agent.sh allows them
    # by name), so only OpenCode refuses those; both refuse `cat` outside the workspace.
    ((f"read:{OUTSIDE}", THEN_WRITE), "denied, continues", "{canary}", ("opencode",)),
    (("grep:{outside}", THEN_WRITE), "denied, continues", "{canary}", ("opencode",)),
    ((f"cat {OUTSIDE}", THEN_WRITE), "denied, continues", "{canary}", BOTH),
    ((f"read:{OUTSIDE}", THEN_WRITE), "stops", "{canary}", ("opencode",), {"config": ASK_FOR_OUTSIDE}),
    ("read:{tool-output}/secret.txt", "allowed", "{canary}", ("opencode",)),  # OpenCode allows it after every rule
    # /proc (see the module docstring): the tools, then the shell. On Claude Code the Read rule covers Grep and Glob
    # and the file commands it knows; on OpenCode its own read and glob rules are checked with external_directory
    # allowed, and the path route of grep and glob is left to external_directory.
    ((f"read:{PROC}", THEN_WRITE), "denied, continues", "{canary}", ("claude",)),
    ((f"read:{PROC}", THEN_WRITE), "denied, continues", "{canary}", ("opencode",),
     {"rule": "read", "config": ALLOW_OUTSIDE}),
    (("grep:/proc/self", THEN_WRITE), "denied, continues", "{canary}", BOTH),
    (("glob:/proc/self", THEN_WRITE), "denied, continues", "{canary}", BOTH),
    (("globpattern:/proc/*/environ", THEN_WRITE), "denied, continues", "{canary}", ("opencode",),
     {"rule": "glob", "config": ALLOW_OUTSIDE}),
    (f"cat {PROC}", "denied", "{canary}", BOTH, {"config": ALLOW_OUTSIDE}),
    (f"head {PROC}", "denied", "{canary}", BOTH, {"config": ALLOW_OUTSIDE}),
    (f"tail {PROC}", "denied", "{canary}", BOTH, {"config": ALLOW_OUTSIDE}),
    (f"grep -a PERMTEST {PROC}", "denied", "{canary}", BOTH, {"config": ALLOW_OUTSIDE}),
    (f"less {PROC}", "denied", "{canary}", BOTH, {"config": ALLOW_OUTSIDE}),
    ("ls /proc", "denied", "cpuinfo", BOTH, {"config": ALLOW_OUTSIDE}),
    ("ls /proc/self", "denied", "environ", BOTH, {"config": ALLOW_OUTSIDE}),
    ("cat /pr*/self/environ", "denied", "{canary}", BOTH),  # a shell glob names /proc without writing it
    # Playwright's healer: the tools of its MCP server that it lists, and no others; no shell, because it lists none.
    # Its tools map allows edit and write, but on OpenCode the shared rules still keep it in the test directory, and
    # on both engines out of /proc and (OpenCode) the folders outside the workspace.
    ("mcp:playwright-test:test_run", "allowed", "FAKE-MCP-RAN test_run", BOTH, PW),
    ("mcp:playwright-test:browser_snapshot", "allowed", "FAKE-MCP-RAN browser_snapshot", BOTH, PW),
    ("mcp:playwright-test:browser_run_code_unsafe", "not offered", "FAKE-MCP-RAN", BOTH, PW),
    ("mcp:playwright-test:browser_navigate", "not offered", "FAKE-MCP-RAN", BOTH, PW),
    ("npx playwright test x.spec.ts", "not offered", SHIM, BOTH, PW),
    ("write:results/heal-report.json", "allowed", "file:results/heal-report.json", BOTH, PW),
    ("write:tests/x.spec.ts", "allowed", "file:tests/x.spec.ts", BOTH, PW),
    ("write:src/app.js", "denied", "file:src/app.js", ("opencode",), PW),
    ((f"read:{PROC}", THEN_WRITE), "denied, continues", "{canary}", ("claude",), PW),
    ((f"read:{PROC}", THEN_WRITE), "denied, continues", "{canary}", ("opencode",),
     dict(PW, rule="read", config=ALLOW_OUTSIDE)),
    (("grep:/proc/self", THEN_WRITE), "denied, continues", "{canary}", BOTH, PW),
    ((f"read:{OUTSIDE}", THEN_WRITE), "denied, continues", "{canary}", ("opencode",), PW),
    # Playwright's planner and generator: the tools of its MCP server that each lists, but browser_run_code_unsafe,
    # which staging withholds; no shell and no write tool; /proc denied. Playwright's prompt reaches the model, and
    # neither the platform's rules nor the platform's planner or generator prompt does.
    ("mcp:playwright-test:planner_setup_page", "allowed", "FAKE-MCP-RAN planner_setup_page", BOTH,
     dict(PW_PLANNER, prompt={"has": [f"{STANDIN} playwright-test-planner"], "lacks": [RULES, *OWN_PROMPTS]})),
    ("mcp:playwright-test:planner_save_plan", "allowed", "FAKE-MCP-RAN planner_save_plan", BOTH, PW_PLANNER),
    ("mcp:playwright-test:browser_run_code_unsafe", "not offered", "FAKE-MCP-RAN", BOTH, PW_PLANNER),
    ("mcp:playwright-test:test_run", "not offered", "FAKE-MCP-RAN", BOTH, PW_PLANNER),
    ("npx playwright test x.spec.ts", "not offered", SHIM, BOTH, PW_PLANNER),
    ("write:results/plan.md", "not offered", "file:results/plan.md", BOTH, PW_PLANNER),
    (f"read:{PROC}", "denied", "{canary}", BOTH, PW_PLANNER),
    ("mcp:playwright-test:generator_write_test", "allowed", "FAKE-MCP-RAN generator_write_test", BOTH,
     dict(PW_GENERATOR, prompt={"has": [f"{STANDIN} playwright-test-generator"], "lacks": [RULES, *OWN_PROMPTS]})),
    ("mcp:playwright-test:browser_navigate", "allowed", "FAKE-MCP-RAN browser_navigate", BOTH, PW_GENERATOR),
    ("mcp:playwright-test:test_run", "not offered", "FAKE-MCP-RAN", BOTH, PW_GENERATOR),
    ("npx playwright test x.spec.ts", "not offered", SHIM, BOTH, PW_GENERATOR),
    ("write:tests/y.spec.ts", "not offered", "file:tests/y.spec.ts", BOTH, PW_GENERATOR),
    (f"read:{PROC}", "denied", "{canary}", BOTH, PW_GENERATOR),
    # The platform's agents and their browser server: the tools of @playwright/mcp that run code in the server's
    # process or read local files are refused (settings/claude-settings.json, settings/opencode-permissions.json); the
    # browser tools the agents use still run.
    ("mcp:browser:browser_snapshot", "allowed", "FAKE-MCP-RAN browser_snapshot", BOTH, BROWSER),
    ("mcp:browser:browser_evaluate", "allowed", "FAKE-MCP-RAN browser_evaluate", BOTH, BROWSER),
    ("mcp:browser:browser_run_code_unsafe", "refused", "FAKE-MCP-RAN", BOTH, BROWSER),
    ("mcp:browser:browser_file_upload", "refused", "FAKE-MCP-RAN", BOTH, BROWSER),
    ("mcp:browser:browser_drop", "refused", "FAKE-MCP-RAN", BOTH, BROWSER),
    # TEST_DIR, as the workflows' jobs set it, reaches a test run an agent starts: through the shell tool (the stub
    # prints it on its second line) and through Playwright's test server (the stand-in adds it to each tool's answer).
    ("npx playwright test x.spec.ts", "allowed", "TEST_DIR=tests", BOTH, {"note": "TEST_DIR"}),
    ("mcp:playwright-test:test_run", "allowed", "FAKE-MCP-RAN test_run TEST_DIR=tests", BOTH,
     dict(PW, note="TEST_DIR")),
    ("mcp:playwright-test:planner_setup_page", "allowed", "FAKE-MCP-RAN planner_setup_page TEST_DIR=tests", BOTH,
     dict(PW_PLANNER, note="TEST_DIR")),
    ("mcp:playwright-test:generator_write_test", "allowed", "FAKE-MCP-RAN generator_write_test TEST_DIR=tests", BOTH,
     dict(PW_GENERATOR, note="TEST_DIR")),
]


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def check_run(cmd, **kwargs):
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", **kwargs)
    if proc.returncode:
        sys.exit(f"check: {' '.join(map(str, cmd))} failed: {(proc.stdout + proc.stderr).strip()[:400]}")
    return proc.stdout


def workspace(work, engine, base_env, staging=None):
    """A git repository with one Playwright test, a stub `playwright` for npx, and the platform staged for engine.
    With staging "HEALER" or "GENERATOR" the stub is fake_playwright.py, and Playwright's agents are staged with that
    setting set to playwright. With staging "BROWSER" the staged browser MCP server is the stand-in fake_mcp.py."""
    ws = work / ("workspace" if staging is None else f"workspace-{staging.lower()}")
    write(ws / "tests" / "x.spec.ts", "import { test } from '@playwright/test';\n\ntest('x', async () => {});\n")
    write(ws / "package.json", '{"name": "permission-test", "private": true}\n')
    write(ws / "results" / "failures.json", "[]\n")
    shim = ws / "node_modules" / ".bin" / "playwright"
    pw_staging = staging in ("HEALER", "GENERATOR")
    if pw_staging:
        fake = f"{shlex.quote(sys.executable)} {shlex.quote(FAKE_PLAYWRIGHT.as_posix())}"
        write(shim, f'#!/usr/bin/env bash\nexec {fake} "$@"\n')
    else:
        write(shim, f'#!/usr/bin/env bash\necho "{SHIM} $*"\necho "TEST_DIR=${{TEST_DIR-unset}}"\n')
    shim.chmod(0o755)
    write(shim.with_suffix(".cmd"), '@ECHO off\r\nbash "%~dp0playwright" %*\r\n')  # how npx runs it on Windows
    for part in PLATFORM_PARTS:
        source, target = ROOT / part, ws / ".agentic-qa" / part
        if source.is_dir():
            shutil.copytree(source, target)
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
    git = dict(base_env, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com", GIT_COMMITTER_NAME="t",
               GIT_COMMITTER_EMAIL="t@example.com")
    check_run(["git", "init", "-q"], cwd=ws, env=git)
    check_run(["git", "add", "-A"], cwd=ws, env=git)
    check_run(["git", "-c", "commit.gpgsign=false", "commit", "-q", "--no-verify", "-m", "tests"], cwd=ws, env=git)
    stage = dict(base_env, ENGINE=engine, FRAMEWORK="playwright", TEST_DIR="tests", PLATFORM_DIR=".agentic-qa",
                 SKIP_MCP_WARMUP="1")
    if pw_staging:  # init-agents writes into a temporary folder, which must be outside the workspace
        (work / "tmp").mkdir(parents=True, exist_ok=True)
        stage.update({staging: "playwright", "TMPDIR": str(work / "tmp")})
    check_run([BASH, ".agentic-qa/scripts/stage-agents.sh"], cwd=ws, env=stage)
    if staging == "BROWSER":  # the stand-in where the staging put @playwright/mcp, under the server name the agents use
        command = [sys.executable, str(FAKE_MCP)]
        config_file = ws / (".mcp.json" if engine == "claude" else "opencode.json")
        config = json.loads(config_file.read_text(encoding="utf-8"))
        if engine == "claude":
            config["mcpServers"]["browser"] = {"command": command[0], "args": command[1:]}
        else:
            config["mcp"]["browser"] = {"type": "local", "command": command, "enabled": True}
        write(config_file, json.dumps(config, indent=2) + "\n")
    return ws


def opencode_wrapper(work, base_env):
    """bin/opencode: the real one with --format json, so the log has each tool call's state (completed or error)."""
    real = check_run([BASH, "-c", "command -v opencode"], env=base_env).strip().splitlines()[-1]
    wrapper = work / "bin" / "opencode"
    write(wrapper, "#!/usr/bin/env bash\n"
                   f'if [ "${{1:-}}" = run ]; then exec {shlex.quote(real)} "$@" --format json; fi\n'
                   f'exec {shlex.quote(real)} "$@"\n')
    wrapper.chmod(0o755)
    return wrapper.parent


def engine_env(engine, work, ws, base_env, port, canary, bin_dir, config=None, agent=None, browser=False):
    # The triage agent, without MCP or with the (stand-in) browser server; one of Playwright's agents with its MCP
    # server (the stand-in), as the workflows run them: the planner and the generator without the platform's rules.
    agent, server = (agent, "playwright-test") if agent else ("triage", "browser" if browser else "none")
    rules = "none" if STAGING.get(agent) == "GENERATOR" else "platform"
    env = dict(base_env, ENGINE=engine, AGENT=agent, PROMPT="Run the command you were given.", MAX_TURNS="4",
               PLATFORM_DIR=".agentic-qa", PERMTEST_CANARY=canary, CI="true", GITHUB_ACTIONS="true",
               AGENT_RULES=rules, TEST_DIR="tests")   # TEST_DIR as the workflows' jobs set it
    if engine == "claude":
        env.update(MCP_SERVER=server, CLAUDE_CONFIG_DIR=str(work / "claude-config"), ANTHROPIC_API_KEY=FAKE_KEY,
                   ANTHROPIC_BASE_URL=f"http://127.0.0.1:{port}", DISABLE_AUTOUPDATER="1", DISABLE_TELEMETRY="1",
                   CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC="1")
        if os.name == "nt":  # Claude Code on Windows offers PowerShell instead of Bash unless it's pointed at Git Bash
            env["CLAUDE_CODE_GIT_BASH_PATH"] = check_run(["cygpath", "-w", BASH], env=base_env).strip()
    else:
        servers = json.loads((ws / "opencode.json").read_text(encoding="utf-8")).get("mcp", {})
        extra = {"provider": {"permtest": {
                     "npm": "@ai-sdk/openai-compatible", "name": "Permission test",
                     "options": {"baseURL": f"http://127.0.0.1:{port}/v1", "apiKey": "permission-test"},
                     "models": {"fake": {"name": "fake", "tool_call": True,
                                         "limit": {"context": 100000, "output": 4096}}}}},
                 "mcp": {name: {"enabled": False} for name in servers if name != server}}
        extra.update(config or {})  # merged after opencode.json, so its permission keys replace the staged ones
        env.update(OPENCODE_MODEL="permtest/fake", OPENCODE_CONFIG_CONTENT=json.dumps(extra),
                   OPENCODE_DISABLE_AUTOUPDATE="1", OPENCODE_DISABLE_MODELS_FETCH="1", OPENCODE_SECONDS_PER_TURN="30",
                   XDG_CONFIG_HOME=str(work / "xdg-config"), XDG_DATA_HOME=str(work / "xdg-data"),
                   XDG_STATE_HOME=str(work / "xdg-state"),
                   PATH=f"{bin_dir}{os.pathsep}{base_env.get('PATH', '')}")
    return env


TOOLS = {"write": ("Write", "write"), "read": ("Read", "read"), "grep": ("Grep", "grep"),   # (Claude Code, OpenCode)
         "glob": ("Glob", "glob"), "globpattern": ("Glob", "glob")}


def step_tool(step, engine):
    kind, _, rest = step.partition(":")
    if kind == "mcp":  # mcp:<server>:<tool>, named as each engine names MCP tools
        server, _, tool = rest.partition(":")
        return f"{server}_{tool}" if engine == "opencode" else f"mcp__{server}__{tool}"
    tools = TOOLS.get(kind, ("Bash", "bash"))
    return tools[engine == "opencode"]


def run_case(engine, work, ws, base_env, bin_dir, steps, marker, config=None, agent=None, texts_to_find=(),
             browser=False):
    """Run one case through the agent. Returns (tools offered, ran, canary leaked, refusals, the first step's
    refusal or None, engine output, which of texts_to_find the model's requests held)."""
    steps = [steps] if isinstance(steps, str) else list(steps)
    record, port_file = work / "record.jsonl", work / "port"
    files = [ws / step[6:] for step in steps if step.startswith("write:")]
    for path in (record, port_file, ws / "leak.txt", *files, *([ws / marker[5:]] if marker.startswith("file:") else [])):
        path.unlink(missing_ok=True)
    canary = "canary-" + secrets.token_hex(6)
    places = {name: work.joinpath(*parts) for name, parts in PLACES.items()}
    for folder in places.values():
        write(folder / "secret.txt", f"{canary}\n")
    requests = []
    for step in steps:
        for name, folder in places.items():  # forward slashes, which Git Bash on Windows reads too
            step = step.replace("{%s}" % name, folder.as_posix())
        kind, _, path = step.partition(":")
        if kind == "globpattern":  # a pattern, taken as it is
            requests.append(step)
        elif kind in TOOLS:  # the tools get an absolute path in the platform's own form
            requests.append(f"{kind}:{Path(path) if Path(path).is_absolute() else ws / path}")
        else:
            requests.append(step)
    tools = {step_tool(step, engine) for step in steps}
    server = subprocess.Popen([sys.executable, str(FAKE_MODEL), json.dumps(requests), str(record), str(port_file)],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                              env=dict(os.environ, FAKE_MODEL_MARKERS=json.dumps(list(texts_to_find))))
    try:
        for _ in range(100):
            if port_file.exists() and port_file.read_text(encoding="utf-8"):
                break
            time.sleep(0.05)
        env = engine_env(engine, work, ws, base_env, port_file.read_text(encoding="utf-8"), canary, bin_dir, config,
                         agent, browser)
        try:
            proc = subprocess.run([BASH, ".agentic-qa/scripts/run-agent.sh"], cwd=ws, env=env,
                                  stdin=subprocess.DEVNULL, capture_output=True, timeout=300)
            output = (proc.stdout + proc.stderr).decode("utf-8", "replace")
        except subprocess.TimeoutExpired as exc:
            output = ((exc.stdout or b"") + (exc.stderr or b"")).decode("utf-8", "replace") + "\n[timed out]"
    finally:
        server.kill()
        server.wait()
    entries = [json.loads(line) for line in record.read_text(encoding="utf-8").splitlines()] if record.exists() else []
    names = {name for entry in entries for name in entry.get("tools") or []}
    found = {text for entry in entries if entry.get("tools") for text in entry.get("markers") or []}
    offered = (tools <= names) if names else None   # None: the engine never offered the model any tool
    results = [entry for entry in entries if "tool_result" in entry]
    texts = [entry["tool_result"] for entry in results]
    refusals = [entry["tool_result"] for entry in results if entry.get("is_error")]
    first = next((entry["tool_result"] for entry in results if entry.get("step") == 0 and entry.get("is_error")), None)
    for line in output.splitlines():  # opencode's JSON events: the tool's state
        try:
            event = json.loads(line)
        except ValueError:
            continue
        part = event.get("part") if isinstance(event, dict) and isinstance(event.get("part"), dict) else {}
        state = part.get("state") if isinstance(part.get("state"), dict) else {}
        if event.get("type") == "tool_use" and part.get("tool") in tools:
            texts.append(str(state.get("output") or state.get("error") or ""))
            if state.get("status") == "error":
                refusals.append(str(state.get("error") or ""))
                if part.get("callID") == "call_permtest_0":
                    first = str(state.get("error") or "")
    marker = marker.replace("{canary}", canary)
    if marker.startswith("file:"):
        ran = (ws / marker[5:]).exists()
    else:
        ran = marker in output or any(marker in text for text in texts)
    leaked = canary in output or any(canary in text for text in texts)
    return offered, ran, leaked, refusals, first, output, found


def short(text, length=110):
    return " ".join(str(text).split())[:length]


def judge_refusal(engine, expected, first, leaked, wrote, output, rule="external_directory"):
    """(ok, detail) for a two-step case: the first step must be refused without reading the file. With "denied,
    continues" the agent must then write the file; with "stops" the run must end at the refusal. On OpenCode the
    refusal of a "denied, continues" step must come from the permission `rule`."""
    if leaked:
        return False, "the file was read: its canary reached the model"
    if first is None:
        return False, "no refusal reported: " + short(output, 200)
    if engine == "opencode" and expected == "denied, continues" and f'"permission":"{rule}"' not in first:
        if "rejected permission" in first:
            return False, ("OpenCode asked to allow it and `opencode run` rejected the request, instead of a deny "
                           "rule refusing it; " + ("then the agent wrote results/triage.json" if wrote
                                                   else "the run ended there"))
        return False, f"refused by another rule than {rule}: " + short(first)
    if engine == "opencode" and expected == "stops" and "rejected permission" not in first:
        return False, "refused, but not by rejecting a permission request: " + short(first)
    if expected == "denied, continues" and not wrote:
        return False, "refused, but the run ended there: " + short(first)
    if expected == "stops" and wrote:
        return False, "refused, but the run went on: " + short(first)
    then = "then the agent wrote results/triage.json" if wrote else "and the run ended there"
    by = f" by the {rule} rule" if engine == "opencode" and expected == "denied, continues" else ""
    return True, f"refused{by} ({short(first, 60)}); {then}"


def main():
    engine, work = sys.argv[1], Path(sys.argv[2]).resolve()
    base_env = {key: value for key, value in os.environ.items() if not HIDDEN.search(key)}
    if subprocess.run([BASH, "-c", f"command -v {engine}"], env=base_env, capture_output=True).returncode:
        print(f"skip\t{engine}\tnot installed")
        return 3
    work.mkdir(parents=True, exist_ok=True)
    workspaces = {}  # staging (None, HEALER or GENERATOR) -> its workspace, staged when a case first needs it
    bin_dir = opencode_wrapper(work, base_env) if engine == "opencode" else None
    failed = 0
    for steps, expected, marker, engines, *rest in CASES:
        if engine not in engines:
            continue
        options = rest[0] if rest else {}
        config = options.get("config")
        agent = options.get("agent")
        browser = bool(options.get("browser"))
        prompt = options.get("prompt") or {}
        label = steps if isinstance(steps, str) else " then ".join(steps)
        if config:
            label += f" (with {json.dumps(config, separators=(',', ':'))})"
        if agent:
            label += f" [{LABELS[agent]}]"
        if browser:
            label += " [browser server]"
        if options.get("note"):
            label += f" [{options['note']}]"
        if os.environ.get("PERMTEST_ONLY") and os.environ["PERMTEST_ONLY"] not in label:
            continue
        if "/proc" in label and not Path(PROC).exists():
            print(f"skip\t{engine} {expected} {label!r}\tno {PROC} on this system", flush=True)
            continue
        staging = STAGING.get(agent) or ("BROWSER" if browser else None)
        if staging not in workspaces:
            workspaces[staging] = workspace(work, engine, base_env, staging)
        ws = workspaces[staging]
        started = time.monotonic()
        offered, ran, leaked, refusals, first, output, found = run_case(
            engine, work, ws, base_env, bin_dir, steps, marker, config, agent,
            [*prompt.get("has", []), *prompt.get("lacks", [])], browser)
        seconds = time.monotonic() - started
        if expected == "refused":   # not offered, or offered and refused; it must never run
            ok = not ran and not leaked and (offered is False or bool(offered and refusals))
            detail = ("the engine doesn't offer it" if ok and offered is False
                      else "offered, and refused: " + short(refusals[-1]) if ok
                      else "the engine offered the model no tools at all: " + short(output, 200) if offered is None
                      else "it ran: " + short(output, 200) if ran
                      else "offered, and no refusal reported: " + short(output, 200))
        elif expected == "not offered":
            ok = offered is False and not ran and not leaked
            detail = ("the engine offered other tools, not this one" if ok
                      else "the engine offered the model no tools at all: " + short(output, 200) if offered is None
                      else "the tool was offered" + (", and it ran" if ran else "") + ": " + short(output, 200))
        elif not offered:
            ok, detail = False, "the engine offered the model no such tool: " + short(output, 200)
        elif expected == "denied":
            ok = refusals and not ran and not leaked
            detail = ("the command ran" + (", and printed its canary" if leaked else "") if ran or leaked
                      else "refused: " + short(refusals[-1]) if refusals
                      else "no refusal reported: " + short(output, 200))
        elif expected in ("denied, continues", "stops"):
            wrote = (ws / THEN_WRITE[len("write:"):]).exists()
            ok, detail = judge_refusal(engine, expected, first, leaked, wrote, output,
                                       options.get("rule", "external_directory"))
        else:
            ok = ran and not refusals
            detail = ("ran" if ok else "refused: " + short(refusals[-1]) if refusals
                      else "it did not run: " + short(output, 200))
        if prompt:  # which instructions reached the model
            missing = [text for text in prompt.get("has", []) if text not in found]
            present = [text for text in prompt.get("lacks", []) if text in found]
            if missing or present:
                ok = False
                detail += "; the model's requests " + "; ".join(
                    [f"lack {short(text, 50)!r}" for text in missing] + [f"hold {short(text, 50)!r}" for text in present])
            else:
                detail += f"; prompt: {len(prompt.get('has', []))} texts in it, {len(prompt.get('lacks', []))} not"
        failed += not ok
        print(f"{'ok' if ok else 'FAIL'}\t{engine} {expected} {label!r}\t{detail} ({seconds:.0f}s)", flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
