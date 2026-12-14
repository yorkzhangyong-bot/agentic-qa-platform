#!/usr/bin/env python3
"""fake_playwright.py — a stand-in for a project's Playwright CLI (node_modules/.bin/playwright) in the tests of
HEALER=playwright (scripts/stage-agents.sh): no Playwright, no network, and none of Playwright's prompts.

  --version                  prints "Version <FAKE_PLAYWRIGHT_VERSION>" (default 1.65.0)
  init-agents --loop=<loop>  writes into the current folder what Playwright 1.65.0's init-agents writes there for
                             claude or opencode: the same files in the same formats, with the same agent names, tools
                             and MCP server, but a stand-in prompt for each agent. Playwright's own prompts are only
                             generated at run time, never kept in this repository.
  run-test-mcp-server        runs fake_mcp.py, the stand-in for Playwright's test MCP server
  anything else              prints "PLAYWRIGHT-STUB-RAN <arguments>", as the permission tests' stub does

Each call is appended to $FAKE_PLAYWRIGHT_LOG, when set, as a JSON line: its arguments and the folder it ran in.
FAKE_PLAYWRIGHT_BREAK makes init-agents write what stage-agents.sh must refuse: "fail" (it fails), "no-<role>" (no
healer, planner or generator agent), "other-server" (a healer tool of another MCP server) or "other-server-<role>"
(a tool of another MCP server for that agent).
"""

import json
import os
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
SERVER = "playwright-test"
# The tools Playwright 1.65.0's agents list, in its order: built-in ones by Claude Code's and OpenCode's names, and
# the test MCP server's. The planner's include browser_run_code_unsafe, which stage-agents.sh withholds.
AGENTS = {
    "playwright-test-healer": {
        "claude": ["Glob", "Grep", "Read", "LS", "Edit", "MultiEdit", "Write"],
        "opencode": ["ls", "glob", "grep", "read", "edit", "write"],
        "mcp": ["browser_console_messages", "browser_evaluate", "browser_generate_locator", "browser_network_request",
                "browser_network_requests", "browser_snapshot", "test_debug", "test_list", "test_run"],
        "extra": {"model": "sonnet", "color": "red"},
    },
    "playwright-test-generator": {
        "claude": ["Glob", "Grep", "Read", "LS"],
        "opencode": ["ls", "glob", "grep", "read"],
        "mcp": ["browser_click", "browser_drag", "browser_evaluate", "browser_file_upload", "browser_handle_dialog",
                "browser_hover", "browser_navigate", "browser_press_key", "browser_select_option", "browser_snapshot",
                "browser_type", "browser_verify_element_visible", "browser_verify_list_visible",
                "browser_verify_text_visible", "browser_verify_value", "browser_wait_for", "generator_read_log",
                "generator_setup_page", "generator_write_test"],
        "extra": {"model": "sonnet", "color": "blue"},
    },
    "playwright-test-planner": {
        "claude": ["Glob", "Grep", "Read", "LS"],
        "opencode": ["ls", "glob", "grep", "read"],
        "mcp": ["browser_click", "browser_close", "browser_console_messages", "browser_drag", "browser_evaluate",
                "browser_file_upload", "browser_handle_dialog", "browser_hover", "browser_navigate",
                "browser_navigate_back", "browser_network_request", "browser_network_requests", "browser_press_key",
                "browser_run_code_unsafe", "browser_select_option", "browser_snapshot", "browser_take_screenshot",
                "browser_type", "browser_wait_for", "planner_setup_page", "planner_save_plan"],
        "extra": {"model": "sonnet", "color": "green"},
    },
}


def prompt(name):
    return (f"FAKE-PLAYWRIGHT-PROMPT {name}: a stand-in, written by tests/playwright-healer/fake_playwright.py, for "
            "the prompt Playwright's init-agents writes.\n")


def write(path, text):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def init_agents(loop):
    broken = os.environ.get("FAKE_PLAYWRIGHT_BREAK", "")
    if broken == "fail":
        print("Error: fake init-agents failed", file=sys.stderr)
        return 1
    if loop not in ("claude", "opencode"):
        print(f"fake_playwright: no stand-in for --loop={loop}", file=sys.stderr)
        return 1
    write("specs/README.md", "# Specs\n")
    write("seed.spec.ts", "import { test } from '@playwright/test';\n\ntest('seed', async ({ page }) => {});\n")
    agents = {name: spec for name, spec in AGENTS.items() if broken != f"no-{name.rsplit('-', 1)[1]}"}
    # (server, tool) pairs: the test MCP server's, and with "other-server[-<role>]" one of the browser server's for that
    # agent (the healer by default).
    mcp = {name: [(SERVER, tool) for tool in spec["mcp"]] for name, spec in agents.items()}
    if broken.startswith("other-server"):
        mcp[f"playwright-test-{broken[len('other-server-'):] or 'healer'}"].append(("browser", "browser_navigate"))
    if loop == "claude":
        for name, spec in agents.items():
            tools = spec["claude"] + [f"mcp__{server}__{tool}" for server, tool in mcp[name]]
            head = [f"name: {name}", f"description: Stand-in for Playwright's {name}", f"tools: {', '.join(tools)}"]
            head += [f"{key}: {value}" for key, value in spec["extra"].items()]
            # Like Playwright's, the file doesn't end with a line break.
            write(f".claude/agents/{name}.md", "---\n" + "\n".join(head) + "\n---\n\n" + prompt(name).rstrip("\n"))
        server = {"command": "npx", "args": ["playwright", "run-test-mcp-server"]}
        write(".mcp.json", json.dumps({"mcpServers": {SERVER: server}}, indent=2))
    else:
        config = {"$schema": "https://opencode.ai/config.json",
                  "mcp": {SERVER: {"type": "local", "command": ["npx", "playwright", "run-test-mcp-server"],
                                   "enabled": True}},
                  "tools": {"playwright*": False}, "agent": {}}
        for name, spec in agents.items():
            write(f".opencode/prompts/{name}.md", prompt(name))
            tools = {tool: True for tool in spec["opencode"]}
            tools.update({f"{server}*{tool}": True for server, tool in mcp[name]})
            config["agent"][name] = {"description": f"Stand-in for Playwright's {name}", "mode": "subagent",
                                     "prompt": f"{{file:.opencode/prompts/{name}.md}}", "tools": tools}
        write("opencode.json", json.dumps(config, indent=2))
    print(f"fake_playwright: init-agents --loop={loop} done")
    return 0


def main(args):
    log = os.environ.get("FAKE_PLAYWRIGHT_LOG")
    if log:
        with open(log, "a", encoding="utf-8") as fh:
            fh.write(json.dumps({"args": args, "cwd": os.getcwd()}) + "\n")
    if args[:1] == ["--version"]:
        print(f"Version {os.environ.get('FAKE_PLAYWRIGHT_VERSION') or '1.65.0'}")
        return 0
    if args[:1] == ["init-agents"]:
        loops = [arg.split("=", 1)[1] for arg in args[1:] if arg.startswith("--loop=")]
        return init_agents(loops[0] if loops else "")
    if args[:1] == ["run-test-mcp-server"]:
        os.execv(sys.executable, [sys.executable, str(HERE / "fake_mcp.py")])
    print("PLAYWRIGHT-STUB-RAN " + " ".join(args))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
