#!/usr/bin/env bash
# run-tests.sh — fixture tests for the platform scripts. No network access or API keys needed.
#
#   anti-cheat.sh    Each tests/anti-cheat/*.diff is applied to a fresh git repo built from tests/anti-cheat/base/.
#                    pass-*.diff must exit 0; fail-*.diff must exit 1 and report the rule in its "# rule:" header.
#                    An optional "# forbidden: a,b" header replaces the default framework forbidden paths.
#   parse-report.sh  Each tests/parse-report/<name>.xml is parsed in a sample project and compared with
#                    tests/parse-report/<name>.expected.json; with no report files the output must be [].
#   write-summary.sh The same sample reports, tests/write-summary/edge-cases.xml and, with triage.json, the
#                    Playwright sample must produce tests/write-summary/<name>.expected.md. No reports, broken
#                    reports, a broken or missing triage file, an unwritable summary and a missing python3 are
#                    checked too; every run must exit 0.
#   fetch-spec.sh    The Spec Kit folder tests/fetch-spec/specs/003-feature must produce
#                    tests/fetch-spec/003-feature.expected.md; an empty folder must fail; a file is copied unchanged.
#   install-deps.sh  With a stub command that fails its first runs: each command runs once when it passes, is
#                    retried 15 s and then 45 s later when it fails, and after 3 attempts fails the step with an
#                    error that names it; the commands get no input.
#   install-browsers.sh  With stub npx, curl, node, sudo and sleep, and a runner's apt setup: one mirror check, then
#                    one install with the system packages and short apt timeouts (removed again) when apt works;
#                    apt-get update and a retry 15 s and 45 s later when it fails; with the mirrors down, or after 3
#                    failures, the browsers without their system packages, going on with a warning when they launch
#                    and failing with the apt error when they don't. Also one answering mirror is enough, no apt
#                    sources, sources.list, a launch failure after a full install, a failed download, several
#                    browsers, nothing for Cypress, other browsers refused, no Playwright, the cache key. And no
#                    workflow, config, script or template installs browsers without naming them.
#   stage-agents.sh  Staging for claude and for opencode in a scratch repo must produce the expected files.
#                    HEALER, with a stand-in for the project's Playwright CLI (tests/playwright-healer/
#                    fake_playwright.py, whose init-agents writes what Playwright 1.65.0's does, with stand-in
#                    prompts): by default, and with HEALER=platform, the platform's healer exactly as before, with
#                    Playwright never called; with HEALER=playwright, for each engine, Playwright's healer in place of
#                    the platform's (whose prompt no staged agent holds), from init-agents with the engine's loop run
#                    in a temporary folder outside the repository (gone afterwards, its seed test and specs/ never in
#                    the repository), its MCP server alone, Claude Code's file without its model line, OpenCode's tools
#                    map as deny rules that allow only its listed MCP tools, and the provenance (version, command,
#                    hashes, changes). A failed init-agents, a missing healer, a healer tool of another server, no
#                    Playwright in the project, another framework and an unknown HEALER fail and stage nothing.
#                    GENERATOR, with the same stand-in: GENERATOR=platform stages exactly what the default does, the
#                    platform's planner and generator; with GENERATOR=playwright, for each engine, Playwright's planner
#                    and generator in their place (whose prompts no staged agent holds), the planner without
#                    browser_run_code_unsafe, and none of the platform's rules for them: on opencode AGENTS.md is
#                    empty and the platform's agents end with AGENT-RULES.md; and the provenance. A missing generator,
#                    a planner tool of another server, another framework, no Playwright in the project and an unknown
#                    GENERATOR fail and stage nothing. HEALER and GENERATOR together: one init-agents run, the rules
#                    for Playwright's healer only.
#   run-agent.sh     With stub `claude` / `opencode` executables, the expected command lines must be built, and a
#                    missing EXPECTED_OUTPUT must fail the run. Playwright's healer gets its listed MCP tools by name
#                    and .mcp.json, only with MCP_SERVER=playwright-test; the platform's healer isn't there to run.
#                    Playwright's planner and generator too, without AGENT-RULES.md (AGENT_RULES=none), which on
#                    opencode needs an empty AGENTS.md; an unknown AGENT_RULES fails.
#   healer input     test-and-heal.yml: healer defaults to platform and is checked first; the heal step runs the
#                    platform's healer with the framework's MCP server and its task unchanged unless healer is
#                    playwright; the staging step keeps the provenance for results/provenance.json; triage, the defect
#                    reports and the verdict don't depend on the healer.
#   generator input  generate-tests.yml: generator defaults to platform and is checked first; the planner and generator
#                    steps run the platform's agents with their tasks unchanged unless generator is playwright, which
#                    runs Playwright's without the rules, with a task that names no platform convention; around them,
#                    with generator playwright only, playwright-agent-files.sh record and check; the provenance goes to
#                    results/provenance.json; no other step, and nothing in test-and-heal.yml, depends on it.
#   heal_label input  test-and-heal.yml: heal_label is an optional string, auto-heal by default, and an empty value
#                    counts as left out; the test job checks it in its second step, before the checkout, byte by byte
#                    (LC_ALL=C inside the function that compares); the heal job searches for its open pull request by
#                    it, naming no label itself, and gives it to the pull request as its label and the start of its
#                    branch name; right after the platform checkout, only for a label other than auto-heal, it checks
#                    that the repository has the label, with its own token and never past a failure, and no later
#                    step that opens, updates or comments on a pull request runs after a failure; no other run block
#                    names `gh label`; the pull-request step as a whole, but for its branch and its label, and the
#                    comment on an updated pull request are as before the input; no other job reads the input, nor
#                    the test job's own keys. Replays of the steps' own run blocks, with a
#                    stand-in `gh` first on the path that logs its arguments and answers `pr list` and `label list`
#                    from prepared files, `pr list` by the --label it was given: the check passes auto-heal,
#                    auto-heal-react, a, 0-9 and 50 characters, and stops a capital letter, a leading hyphen, a space,
#                    _, / and ., and 51 characters, with the message that names heal_label; without the setting (left
#                    out, empty, or auto-heal written out) no label step runs, gh gets the one search it got before
#                    the input, word for word, and no label call, and the open pull request is found; with a label of
#                    the caller's own, each label finds its own pull request and not the other's, and none when only
#                    the other's is open; the label check makes one `label list` call, argument by argument, and
#                    passes when the list holds the label, in any case; when it does not, it fails with an ::error::
#                    that names the label and says how to create it, and when the list can't be read, with an
#                    ::error:: that names the label and says that the read failed; it creates no label, and after it
#                    has failed only five known steps run, none of which looks for, opens, updates or comments on a
#                    pull request.
#   TEST_DIR         Both workflows: every job that holds a test run (RUN_CMD) or an agent step (run-agent.sh) sets
#                    TEST_DIR at job level to the caller's test_dir, else the framework's default, and no step of such
#                    a job sets another. These are the test, triage, heal and report-defects jobs and the generate
#                    job. That the value reaches a test run an agent starts is checked on the real engines (agent
#                    permissions, below).
#   playwright-agent-files.sh  A seed test the agents' tools created is removed, one the project had stays (tracked or
#                    not); changes outside the test directory since `record` fail the check (a plan in specs/, a
#                    changed README, a deleted file, a file changed again), files in results/ and changes from before
#                    don't; check without record, and a wrong mode, are usage errors.
#   check-workspace.sh  Each job of both workflows that runs agents and then steps with APP_ENV (heal, generate) is
#                    replayed in a scratch workspace: its workspace_prepare_command, record, check and scratch deletion
#                    steps run as the workflow has them, a stub changes files for each agent step, and the replay
#                    stops at the first failing step. A file planted in node_modules/.bin or in the .venv the prepare
#                    command made, a changed platform or check script, a record changed to match, a changed tracked
#                    file, .git/config or a retargeted symlink must stop the job at the check, before any step with
#                    APP_ENV; the agents' own changes, scratch files and that .venv must not, and the scratch files
#                    must be gone, .pyc files and app data in scratch globs too, also one the agents' app wrote after
#                    the check. The prepare step runs after the install and before the record, without APP_ENV; the
#                    record comes before the first agent step, the check right after the agent steps, the deletion
#                    right before the first step with APP_ENV; without the inputs neither new step runs; no step with
#                    APP_ENV may run after a failed check. The script on its own: a mode change, a removed file and a
#                    retargeted symlink count, git status doesn't, TEST_DIR at check time can't widen the record, the
#                    scratch paths' untracked files are deleted (globs reach nested folders, never the test directory;
#                    a tracked file there still counts), clean deletes again with the record's patterns, and scratch
#                    paths that could delete too much are refused; usage errors.
#   check-triage.sh  A triage.json that classifies every failure must pass, and one that classifies some of them
#                    must pass with a warning. Nothing to triage, a missing failures.json, a missing, empty or broken
#                    triage.json, one without an "items" array, and one that classifies none of the failures must
#                    each fail with the "No triage result" error and its reason.
#   locator-check.sh  On git histories of healed tests (tests/locator-check/), with a failing run and recorded
#                    probe output: another button's name and a button turned link must be ❌ and make a draft; a
#                    test ID and a label without a snapshot ❓ without a draft; a strict-mode fix and a page object
#                    locator over several lines ✅; a listed rename passes and is logged; Cypress is skipped; no
#                    changed locator passes. A page object's container and a const scope that the tests only chain
#                    getByRole on show their element after (❓ for their CSS before); a locator a test counts that
#                    matched two elements at once is ⚠️ ambiguous, listing them, without a draft or the strict-mode
#                    error, one an assertion found nothing for says so, and a mismatch still makes the draft. With the
#                    record of the green run before the drift (tests/locator-check/record.jsonl, written by `record`
#                    with an APP_ENV): a CSS rename that keeps the element, a test ID, an XPath, and names whose test
#                    data changed (a long number such as an epoch timestamp, an ISO date and a time, a 6-digit id and
#                    an ISO date-time) are ✅; names that differ in a short number (Page 2 -> Page 3, 3 -> 4 comments,
#                    a 5-digit ticket, a user's counter next to a timestamp) are ❌ and make the draft, as is a CSS
#                    locator healed to a look-alike button,
#                    containers stay ❓, two elements at once match the same two; a record from outside the history,
#                    older than 30 days or of other tests is ignored, as is a missing one, and the section says why.
#                    The record keeps role, name and count per locator and test only: no snapshot, no container's
#                    content, no APP_ENV value, names clipped. probe, record and history modes on their own. The
#                    probe's hook (scripts/locator-probe/playwright.cjs) runs against a stand-in @playwright/test:
#                    once per test, actions before and assertions after they run, a container through the locators
#                    chained on it, two elements at once as a count and snapshots, none without waiting; in record
#                    mode every locator and those it was built on, waiting at most 2 s before an action. The same
#                    check with a real browser is tests/locator-probe/run.sh (CI).
#   platform checkout  tests/platform-checkout/check.py reads the workflows a consumer calls and builds each sparse
#                    checkout of the platform with git, as actions/checkout does. None may use cone mode or hold
#                    evals/, tests/, BACKLOG.md, README.md or .github/; every agent job must run
#                    check-platform-checkout.sh before its first agent; every platform path a job's steps, scripts
#                    and agents name must be in that job's checkout; the triage eval's workspace must have the same
#                    parts. From the agent jobs' checkout, stage-agents.sh must stage every framework for both
#                    engines, run-agent.sh must find what it hands Claude Code, and locator-check.sh the probe.
#                    check-platform-checkout.sh must pass that checkout, and fail a full one and one with BACKLOG.md.
#   report-defects.sh  prepare on tests/report-defects/triage.json + failures.json must produce
#                    defect-candidates.expected.json; fingerprints must match their definition, survive other timings,
#                    ids and line numbers, and change with the error. publish runs with a stub `gh`: new issues, a
#                    comment on an open issue, failed gh calls (never a failed run), missing and stray reports.
#   load-app-env.sh  Each tests/load-app-env/<name>.env is passed as APP_ENV: "# expect: ok" fixtures must produce
#                    <name>.expected in $GITHUB_ENV with every value masked; "# expect: error on line N…" fixtures
#                    must fail naming those lines and load nothing. No value may be printed outside ::add-mask::.
#                    Also: CRLF, empty values, % in masks, -- COMMAND, --check, and a guard that no agent step and
#                    no job-wide env in the workflows gets APP_ENV.
#   race-free assertions rule  AGENT-RULES.md and the generator and healer prompts of every framework must hold the
#                    rule "Assert on the result of this action, never on state left over from before it", with the
#                    framework's response wait, the status example (422) and a bad and a good example; and the check
#                    must notice a prompt the rule was removed from.
#   scenario-questions rule  AGENT-RULES.md and the planner prompts of every framework must hold the rule "For every
#                    requirement, plan the obvious case, then ask these questions and add a scenario for each that
#                    applies" with its five questions and the per-requirement listing; the planners also the plan's
#                    "Scenario questions per requirement" table and a bad and a good plan; the generator prompts the
#                    five questions. Line breaks inside a sentence don't matter. And the check must notice a prompt
#                    the rule was removed from.
#   cleanup rule     AGENT-RULES.md and the generator and healer prompts of every framework must hold the rule that a
#                    test registers its cleanup immediately after creation, never relies on the end of the test body
#                    for it and never depends on counts, ordering or the first item of a shared list, with the
#                    framework's per-test teardown and a bad and a good example.
#   known-behaviour rule  AGENT-RULES.md and the planner and generator prompts of every framework must hold the rule
#                    that tests assert the documented actual behaviour of a spec's known-behaviour section, not the
#                    ideal; the planners also the plan's "Known behaviour from the spec" table. Each check must notice
#                    a prompt the rule was removed from.
#   locator-copies rule  AGENT-RULES.md and the healer prompts of every framework must hold the rule that, when a
#                    locator must change because the app renamed something, the healer updates every copy of that
#                    locator in the test code (all page objects, components, fixtures and specs), not only the one
#                    in the failing test, and still changes locators only, never assertions. The check must notice
#                    the rule's sentence missing from each of those files.
#   role-and-name-first rule  AGENT-RULES.md and the Playwright healer prompt must hold the rule that a locator
#                    that has to change becomes a role+name locator, else a label, placeholder or text locator, if one
#                    uniquely matches the same element, and stays CSS only when none does, with a comment why; never
#                    an assertion changed, also not through the locator's name. The check must notice the rule's
#                    sentence missing from either file.
#   app-server.sh    Stub apps (tests/app-server/app.py) on a free port: start waits until the URL answers (a 401
#                    counts, a 404 doesn't), leaves the app running, and fails at once when the command exits, after
#                    the timeout when the app never answers (stopping it again), when something already answers at
#                    the URL, or when the app is already running; stop ends the app's whole process group, waits
#                    until the URL no longer answers, prints the end of the log and deletes it, does nothing without
#                    an app, and fails when something still answers afterwards. APP_ENV reaches the app through
#                    load-app-env.sh --, APP_ENV itself doesn't. Usage errors. The start keeps a clock file (the log's
#                    size with the time, each time it grew) and the ready mark, the stop ends the clock's loop and
#                    deletes both (only with APP_SERVER_CLOCK=1; without it neither is written), and app-log.sh reads
#                    the running app's start-up and requests with their times. And
#                    a guard on the workflows: no agent step runs while an app started with APP_ENV is up, every start
#                    runs only with app_start_command and has a stop that runs after a failure too. Skipped on Windows
#                    (needs process groups and curl).
#   app-log.sh       tests/app-log/redaction.log, with redaction.env as APP_ENV, must come out line by line as
#                    redaction.expected, with no APP_ENV value of 4 characters or more left, in any of the encodings
#                    apps print (JSON escapes, URL-encoding in either case, entities, base64 at any offset) or inside
#                    another secret; an unfinished last line and a line over 64 KB never go in, and long lines take
#                    linear time. The excerpt keeps the
#                    start-up and the failing tests' times (Playwright: each failed attempt's, from its
#                    error-context.md and the test's time; Cypress: a failing suite's; Selenium: the whole run, saying
#                    why), the problems with their stack traces, the first and last lines within its limits, no ANSI
#                    colours or progress redraws, a long line cut after the redaction; nothing without a log, no older
#                    excerpt left, and an app that printed nothing says so. The workflow: triage_app_logs is an
#                    optional boolean, false by default; only the test job runs app-log.sh, right after a failed test
#                    run with triage_app_logs and app_start_command, before the stop, never failing the job, and only
#                    its start keeps the clock, with triage_app_logs; the triage step's run block, replayed, names the
#                    file in the prompt only then and with a file that isn't empty; triage.md and AGENT-RULES.md never
#                    mention it.
#   evals/triage/run-eval.py  --check accepts evals/triage/cases.jsonl and lists what hide mode deletes; it rejects
#                    a bad label and a workspace file that gives an answer away. Runs with a stub engine (every
#                    failure SELECTOR_DRIFT, 3 cases x 2 runs) must report the expected scores, with the accuracy's
#                    95% range (Wilson's interval), the Accepted count beside it and each case's agreement; --check
#                    refuses an also_accepted label that isn't safer than the expected one (never SELECTOR_DRIFT) or
#                    has no reason, and accepts a safer one; the CI prompt, the
#                    result-file metadata and the engine's full-transcript flags (claude and opencode); a run whose
#                    log quotes the answer key is invalid; opencode's database is created before the parallel runs;
#                    and a missing triage.json is explained (startup error, turn limit, timeout, rejected permission,
#                    wrong place, last message); a multi-line error (a reporter's own text) reaches the JUnit report
#                    unchanged. Each attempt's error-context.md is built as Playwright 1.65 writes it, in the folder
#                    Playwright names (checked against a real Kestrel run): the case's page snapshot leaves the
#                    report for the file (a one-line error with one is still completed), an attempt without an
#                    "Error Context:" line gets one, and a malformed snapshot or path is refused. --no-snapshots
#                    writes no such file, with the same report, and its
#                    result file says so. A case that names a project (evals/triage/projects/<name>/) gets that
#                    project's files and no others, and its error-context.md files take their test source from it
#                    (T35, checked against its real Kestrel run), while a case without one keeps the sample project
#                    (T22's frame); --check refuses a project that isn't a folder there. A case's app log reaches its workspace (results/app-log.txt) with the
#                    triage step's APP_LOG_PROMPT in its prompt, only with --app-logs; a leaky app log, and a triage
#                    step that no longer adds APP_LOG_PROMPT, are refused. Hide mode (CI set) runs on a scratch clone: it must delete all of
#                    evals/ and the rest of the answer key, .git included, before the stub agent looks for it, report
#                    that agent's run as invalid and unscored, and refuse to delete a .git with uncommitted work. No
#                    model API is called.
#   agent permissions  tests/engine-permissions/check.py runs the real claude and opencode, as staged for CI, against
#                    a fake model (fake_model.py) that plays a fixed script of tool calls: `ls && env`, `ls; env`,
#                    `ls | env`, `echo $(env)`, `ls\nenv`, backticks, `$VAR`, redirects and a quoted `|` must be
#                    refused without running; `npx playwright test x.spec.ts`, `git status` and writing
#                    results/triage.json must work; OpenCode must refuse writing application source. A file outside
#                    the workspace must be refused (`cat` on both engines; OpenCode's read and grep too, by its
#                    external_directory rule), and the agent must then go on to write results/triage.json. With that
#                    rule back at OpenCode's default "ask", the run must end at the refusal; OpenCode's folder for
#                    truncated output must stay readable. Playwright's healer (HEALER=playwright, with the stand-in
#                    init-agents and a stand-in test MCP server the engine starts as staged) may run the MCP tools it
#                    lists (test_run, browser_snapshot), isn't offered the ones it doesn't (browser_run_code_unsafe,
#                    browser_navigate) nor a shell, may write results/ and tests, and is refused /proc on both engines,
#                    application source and paths outside the workspace on OpenCode. Playwright's planner and generator
#                    (GENERATOR=playwright) may run their own MCP tools, aren't offered browser_run_code_unsafe, test_run,
#                    a shell or a write tool, are refused /proc, and get Playwright's prompt without AGENT-RULES.md or
#                    the platform's planner or generator prompt, while a platform agent gets the rules (the fake model
#                    reports which texts each request holds). The platform's triage agent with a stand-in browser
#                    server: browser_run_code_unsafe, browser_file_upload and browser_drop refused on both engines,
#                    browser_snapshot and browser_evaluate run. TEST_DIR, which the engine gets as the workflows' jobs
#                    set it, must reach a test run an agent starts, on both engines: `npx playwright test x.spec.ts`
#                    through the shell tool, and test_run, planner_setup_page and generator_write_test of Playwright's
#                    test server, must show TEST_DIR=tests. Skipped when an engine isn't
#                    installed, unless REQUIRE_ENGINES=1 (as in CI). The stage-agents.sh checks also cover the
#                    permission files: no allow in an OpenCode agent file, the metacharacter denies after every allow
#                    rule, the same denies for Claude Code, and external_directory denied in OpenCode; on both engines
#                    the denies for browser_run_code_unsafe, browser_file_upload and browser_drop, and no agent prompt
#                    that names them.
#
# Usage: bash tests/run-tests.sh          (exit code 0 when every check passes)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
passed=0
failed=0
ok() { passed=$((passed + 1)); printf '  ok    %s\n' "$1"; }
bad() { failed=$((failed + 1)); printf '  FAIL  %s\n' "$1"; printf '%s\n' "${2:-}" | sed 's/^/        /'; }

echo "anti-cheat.sh"
repo="$work/repo"
mkdir -p "$repo"
cp -R "$root/tests/anti-cheat/base/." "$repo/"
git -C "$repo" init -q
git -C "$repo" config user.email ci@example.com
git -C "$repo" config user.name ci
git -C "$repo" config core.autocrlf false
git -C "$repo" add -A
git -C "$repo" commit -qm base
default_forbidden="src/main/,cypress/support/commands.*"
for fixture in "$root"/tests/anti-cheat/*.diff; do
  name="$(basename "$fixture" .diff)"
  git -C "$repo" reset -q --hard
  git -C "$repo" clean -qfdx
  if ! git -C "$repo" apply "$fixture"; then
    bad "$name" "the fixture does not apply to tests/anti-cheat/base"
    continue
  fi
  forbidden="$(sed -n 's/^# forbidden: //p' "$fixture")"
  rule="$(sed -n 's/^# rule: //p' "$fixture")"
  set +e
  output="$(cd "$repo" && bash "$root/scripts/anti-cheat.sh" "${forbidden:-$default_forbidden}" HEAD 2>&1)"
  code=$?
  set -e
  case "$name" in
    pass-*)
      if [ "$code" -eq 0 ]; then ok "$name"; else bad "$name" "expected exit 0, got $code"$'\n'"$output"; fi
      ;;
    fail-*)
      if [ "$code" -eq 1 ] && grep -qF "[$rule]" <<< "$output"; then
        ok "$name"
      else
        bad "$name" "expected exit 1 reporting [$rule], got $code"$'\n'"$output"
      fi
      ;;
    *)
      bad "$name" "fixture names must start with pass- or fail-"
      ;;
  esac
done

echo
echo "parse-report.sh"
project="$work/project"
mkdir -p "$project/tests" "$project/cypress/e2e" "$project/src/test/java/com/acme"
touch "$project/tests/checkout.spec.ts" "$project/cypress/e2e/login.cy.ts" "$project/src/test/java/com/acme/LoginTest.java"
for fixture in "$root"/tests/parse-report/*.xml; do
  name="$(basename "$fixture" .xml)"
  rm -rf "$project/results"
  mkdir -p "$project/results"
  cp "$fixture" "$project/results/"
  (cd "$project" && bash "$root/scripts/parse-report.sh" 'results/*.xml' > /dev/null)
  if python3 - "$project/results/failures.json" "${fixture%.xml}.expected.json" <<'PY'
import json
import sys

actual, expected = (json.load(open(path, encoding="utf-8")) for path in sys.argv[1:3])
sys.exit(0 if actual == expected else 1)
PY
  then
    ok "$name"
  else
    bad "$name" "results/failures.json differs from $(basename "${fixture%.xml}").expected.json:"$'\n'"$(cat "$project/results/failures.json")"
  fi
done
rm -rf "$project/results"
set +e
output="$(cd "$project" && bash "$root/scripts/parse-report.sh" 'results/*.xml' 2>&1)"
code=$?
set -e
if [ "$code" -eq 0 ] && [ "$(cat "$project/results/failures.json")" = "[]" ]; then
  ok "no-report-files"
else
  bad "no-report-files" "expected exit 0 and [], got exit $code"$'\n'"$output"
fi

echo
echo "write-summary.sh"
summary="$work/summary.md"
summary_reports() {  # summary_reports <report>...: make these the only files in the sample project's results/
  rm -rf "$project/results"
  mkdir -p "$project/results"
  if [ "$#" -gt 0 ]; then cp "$@" "$project/results/"; fi
}
summary_run() {  # summary_run <framework> <arg>...: run write-summary.sh in the sample project; sets $code
  rm -f "$summary"
  set +e
  (cd "$project" && env GITHUB_STEP_SUMMARY="$summary" FRAMEWORK="$1" COMMIT_SHA=0123456789abcdef0123456789abcdef01234567 \
    GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=acme/shop SUMMARY_TITLE="${SUMMARY_TITLE:-}" \
    bash "$root/scripts/write-summary.sh" "${@:2}" > "$work/summary.log" 2>&1)
  code=$?
  set -e
}
summary_expect() {  # summary_expect <name>: exit 0 and exactly tests/write-summary/<name>.expected.md
  if [ "$code" -eq 0 ] && diff -u "$root/tests/write-summary/$1.expected.md" "$summary" > "$work/summary.diff" 2>&1; then
    ok "$1"
  else
    bad "$1" "exit $code"$'\n'"$(cat "$work/summary.diff" "$work/summary.log" 2> /dev/null)"
  fi
}
check_texts() {  # check_texts <name> <file> <+present|-absent>...: exit 0, and each text is (+) or isn't (-) in the file
  local name="$1" file="$2" problems="" item
  shift 2
  for item in "$@"; do
    if grep -qF -- "${item:1}" "$file" 2> /dev/null; then
      [ "${item:0:1}" = + ] || problems+="unexpected: ${item:1}"$'\n'
    else
      [ "${item:0:1}" = - ] || problems+="missing: ${item:1}"$'\n'
    fi
  done
  if [ "$code" -eq 0 ] && [ -z "$problems" ]; then
    ok "$name"
  else
    bad "$name" "exit $code"$'\n'"$problems$(cat "$file" 2> /dev/null)"
  fi
}
summary_check() {  # summary_check <name> <+present|-absent>...: check_texts on the write-summary.sh output
  local name="$1"
  shift
  check_texts "$name" "$summary" "$@"
}
for name in playwright cypress surefire passing; do
  case "$name" in surefire) framework=selenium ;; passing) framework=playwright ;; *) framework="$name" ;; esac
  summary_reports "$root/tests/parse-report/$name.xml"
  summary_run "$framework" 'results/*.xml'
  summary_expect "$name"
done
summary_reports "$root/tests/write-summary/edge-cases.xml"
summary_run selenium 'results/*.xml'
summary_expect edge-cases
summary_reports "$root/tests/parse-report/playwright.xml"
summary_run playwright 'results/*.xml' "$root/tests/write-summary/triage.json"
summary_expect with-triage
summary_reports "$root/tests/parse-report/cypress.xml"
summary_run cypress 'results/*.xml' "$root/tests/write-summary/triage.json"
summary_check not-triaged "+| Test | File | Error | Triage |" "+| _not triaged_ |"
summary_reports "$root/tests/parse-report/playwright.xml"
printf '{"items": [{"name": "checkout > applies a coupon", "classname": "other", "classification": "FLAKY", "reason": "Passed on re-run."}]}\n' \
  > "$work/triage-retyped.json"
summary_run playwright 'results/*.xml' "$work/triage-retyped.json"
summary_check retyped-triage-name "+| **FLAKY**: Passed on re-run. |"
summary_reports "$root/tests/parse-report/playwright.xml" "$root/tests/parse-report/passing.xml"
summary_run playwright 'results/*.xml'
summary_check multiple-reports "+**Total** 4 " "+**Passed** 3 " "+**Failed** 1 " "+**Duration** 5.2s"
summary_reports
summary_run playwright 'results/*.xml'
summary_check no-reports "+No tests found" "-**Total**"
summary_reports "$root/tests/parse-report/passing.xml"
head -c 300 "$root/tests/parse-report/playwright.xml" > "$project/results/broken.xml"
summary_run playwright 'results/*.xml'
summary_check unparsable-report "+could not parse" "+results/broken.xml" "+**Total** 2 " "+**Passed** 2 "
summary_reports "$root/tests/parse-report/playwright.xml"
printf 'not json\n' > "$work/triage-broken.json"
summary_run playwright 'results/*.xml' "$work/triage-broken.json"
summary_check unparsable-triage "+could not read the triage file" "+| Checkout " "-| Triage |"
summary_run playwright 'results/*.xml' "$work/no-such-triage.json"
summary_check missing-triage "+No triage results" "-| Triage |"
summary_reports "$root/tests/parse-report/passing.xml"
SUMMARY_TITLE="Test results after healing" summary_run playwright 'results/*.xml'
summary_check custom-title "+## Test results after healing: playwright @"
set +e
(cd "$project" && env GITHUB_STEP_SUMMARY="$work/no-such-dir/summary.md" bash "$root/scripts/write-summary.sh" \
  'results/*.xml' > "$work/summary.log" 2>&1)
code=$?
set -e
if [ "$code" -eq 0 ]; then
  ok "unwritable-summary"
else
  bad "unwritable-summary" "expected exit 0 even when the summary can't be written, got $code"$'\n'"$(cat "$work/summary.log")"
fi
rm -f "$summary"
set +e
(cd "$project" && env PATH=/nonexistent GITHUB_STEP_SUMMARY="$summary" "$BASH" "$root/scripts/write-summary.sh" \
  'results/*.xml' > "$work/summary.log" 2>&1)
code=$?
set -e
summary_check no-python3 "+python3 is not installed"

echo
echo "fetch-spec.sh"
specs="$work/spec-project"
mkdir -p "$specs/specs/empty"
cp -R "$root/tests/fetch-spec/specs/." "$specs/specs/"
if (cd "$specs" && SPEC_PATH=specs/003-feature SPEC_OUT=folder.md bash "$root/scripts/fetch-spec.sh" 2> /dev/null) \
   && diff -u "$root/tests/fetch-spec/003-feature.expected.md" "$specs/folder.md" > "$work/fetch.diff"; then
  ok "spec-kit-folder"
else
  bad "spec-kit-folder" "$(cat "$work/fetch.diff" 2> /dev/null)"
fi
if (cd "$specs" && SPEC_PATH=specs/empty SPEC_OUT=empty.md bash "$root/scripts/fetch-spec.sh" 2> /dev/null); then
  bad "empty-folder-fails" "expected a non-zero exit for a folder without any spec files"
else
  ok "empty-folder-fails"
fi
if (cd "$specs" && SPEC_PATH=specs/003-feature/spec.md SPEC_OUT=file.md bash "$root/scripts/fetch-spec.sh" 2> /dev/null) \
   && cmp -s "$specs/specs/003-feature/spec.md" "$specs/file.md"; then
  ok "single-file-unchanged"
else
  bad "single-file-unchanged" "SPEC_PATH pointing at a file must copy it unchanged"
fi

echo
echo "install-deps.sh, install-browsers.sh"
istubs="$work/install-stubs"
istate="$work/install-state"
iproject="$work/install-project"
iapt="$work/install-apt"
mkdir -p "$istubs" "$iproject" "$iapt/sources.list.d" "$iapt/apt.conf.d" "$work/install-no-apt" "$work/install-old-apt"
# A runner's apt setup (APT_ETC), as on GitHub's Ubuntu images: ubuntu.sources points at a list of three mirrors.
printf 'http://azure.archive.test/ubuntu/\tpriority:1\nhttps://archive.test/ubuntu/\tpriority:2\nhttps://security.test/ubuntu/\tpriority:3\n' \
  > "$iapt/apt-mirrors.txt"
printf 'Types: deb\nURIs: mirror+file:%s\nSuites: resolute resolute-updates\nComponents: main universe\n' \
  "$iapt/apt-mirrors.txt" > "$iapt/sources.list.d/ubuntu.sources"
printf '# deb http://commented.test/ubuntu jammy main\ndeb [arch=amd64] http://old.test/ubuntu jammy main universe\n' \
  > "$work/install-old-apt/sources.list"
# Stubs that log each call to $INSTALL_STATE/calls and never wait: npx (Playwright's CLI; the first
# STUB_DEPS_FAILS installs with --with-deps fail as apt does when a mirror can't be resolved), curl (the mirror
# check; the hosts in STUB_UNREACHABLE, or all, don't answer), node (the launch check; STUB_LAUNCH_FAILS lists the
# browsers that don't launch), sudo (what tee would write goes to $INSTALL_STATE/tee), sleep, and
# `flaky <name> <n>`, an install command that fails its first n runs.
cat > "$istubs/npx" <<'STUB'
#!/usr/bin/env bash
echo "npx $*" >> "$INSTALL_STATE/calls"
case " $* " in
  *" --version "*)
    [ "${STUB_VERSION_EXIT:-0}" -eq 0 ] || exit "$STUB_VERSION_EXIT"
    echo "Version ${STUB_VERSION:-1.65.0}" ;;
  *" install --with-deps "*)
    n=$(( $(cat "$INSTALL_STATE/deps" 2> /dev/null || echo 0) + 1 ))
    echo "$n" > "$INSTALL_STATE/deps"
    if [ "$n" -le "${STUB_DEPS_FAILS:-0}" ]; then
      echo "E: Failed to fetch http://archive.ubuntu.com/ubuntu/pool/main/f/fonts-freefont/fonts-freefont-ttf_all.deb  Temporary failure resolving 'archive.ubuntu.com'" >&2
      exit 100
    fi ;;
  *" install "*) exit "${STUB_PLAIN_EXIT:-0}" ;;
esac
STUB
cat > "$istubs/curl" <<'STUB'
#!/usr/bin/env bash
urls=()
timeout=""
while [ $# -gt 0 ]; do
  case "$1" in
    --max-time) timeout="$2"; shift ;;
    http://*|https://*) urls+=("$1") ;;
  esac
  shift
done
echo "curl --max-time $timeout ${urls[*]}" >> "$INSTALL_STATE/calls"
for url in "${urls[@]}"; do
  host="${url#*://}"
  host="${host%%/*}"
  case " ${STUB_UNREACHABLE:-} " in
    *" all "*|*" $host "*) echo 000 ;;
    *) echo 200 ;;
  esac
done
STUB
cat > "$istubs/node" <<'STUB'
#!/usr/bin/env bash
echo "launch $3" >> "$INSTALL_STATE/calls"
case " ${STUB_LAUNCH_FAILS:-} " in
  *" $3 "*) echo "browserType.launch: error while loading shared libraries: libnss3.so" >&2; exit 1 ;;
esac
STUB
cat > "$istubs/sudo" <<'STUB'
#!/usr/bin/env bash
echo "sudo $*" >> "$INSTALL_STATE/calls"
if [ "$1" = -n ] && [ "$2" = tee ]; then cat > "$INSTALL_STATE/tee"; fi
STUB
cat > "$istubs/sleep" <<'STUB'
#!/usr/bin/env bash
echo "sleep $*" >> "$INSTALL_STATE/calls"
STUB
cat > "$istubs/flaky" <<'STUB'
#!/usr/bin/env bash
n=$(( $(cat "$INSTALL_STATE/$1" 2> /dev/null || echo 0) + 1 ))
echo "$n" > "$INSTALL_STATE/$1"
echo "run $1" >> "$INSTALL_STATE/calls"
if [ "$n" -le "$2" ]; then echo "flaky $1: failing (run $n)" >&2; exit 7; fi
STUB
chmod +x "$istubs"/*
install_run() {  # install_run <script> [VAR=value]... [-- ARG...]: scripts/<script> with the stubs; sets $code
  local script="$1" vars=() args=()
  shift
  while [ $# -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
  [ $# -eq 0 ] || { shift; args=("$@"); }
  rm -rf "$istate"
  mkdir -p "$istate"
  set +e
  (cd "$iproject" && env PATH="$istubs:$PATH" INSTALL_STATE="$istate" GITHUB_OUTPUT="$istate/output" \
    PLATFORM_DIR="$root" APT_ETC="$iapt" ${vars[@]+"${vars[@]}"} bash "$root/scripts/$script" \
    ${args[@]+"${args[@]}"}) > "$work/install.out" 2>&1
  code=$?
  set -e
  cat "$istate/output" "$istate/tee" >> "$work/install.out" 2> /dev/null || true
}
install_check() {  # install_check <name> <exit> <calls, joined with ;> [+present|-absent]...: about the last install_run
  local name="$1" want="$2" want_calls="$3" calls problems="" item
  shift 3
  calls=""
  if [ -f "$istate/calls" ]; then calls="$(tr '\n' ';' < "$istate/calls")"; fi
  calls="${calls%;}"
  [ "$code" -eq "$want" ] || problems+="exit $code (want $want)"$'\n'
  [ "$calls" = "$want_calls" ] || problems+="calls: $calls"$'\n'"want:  $want_calls"$'\n'
  for item in "$@"; do
    if grep -qF -- "${item:1}" "$work/install.out"; then
      [ "${item:0:1}" = + ] || problems+="unexpected: ${item:1}"$'\n'
    else
      [ "${item:0:1}" = - ] || problems+="missing: ${item:1}"$'\n'
    fi
  done
  if [ -z "$problems" ]; then ok "$name"; else bad "$name" "$problems$(cat "$work/install.out")"; fi
}
install_run install-deps.sh "INSTALL_SCRIPT=flaky a 0"$'\n'"flaky b 0"
install_check install-deps-runs-each-command 0 "run a;run b" "-::warning" "-::error"
install_run install-deps.sh "INSTALL_SCRIPT=flaky a 2"$'\n'"flaky b 0"
install_check install-deps-retries-a-failing-command 0 "run a;sleep 15;run a;sleep 45;run a;run b" \
  "+::warning title=Install::'flaky a 2' failed (exit code 7, attempt 1 of 3); retrying in 15s." "-::error"
install_run install-deps.sh "INSTALL_SCRIPT=flaky a 3"$'\n'"flaky b 0"
install_check install-deps-gives-up-after-three-attempts 7 "run a;sleep 15;run a;sleep 45;run a" \
  "+::error title=Install::'flaky a 3' failed 3 times (exit code 7)."
install_run install-deps.sh "INSTALL_SCRIPT=cat"$'\n'"flaky b 0"
install_check install-deps-commands-get-no-input 0 "run b"
install_run install-deps.sh "INSTALL_SCRIPT=flaky a 0" INSTALL_RETRY_DELAYS=soon
install_check install-deps-rejects-bad-delays 2 "" "+INSTALL_RETRY_DELAYS must be whole seconds"
version="npx --no -- playwright --version"
deps="npx --no -- playwright install --with-deps chromium"
plain="npx --no -- playwright install chromium"
probe="curl --max-time 5 http://azure.archive.test/ubuntu/ https://archive.test/ubuntu/ https://security.test/ubuntu/"
conf="$iapt/apt.conf.d/99-agentic-qa-timeouts"
timeouts_on="sudo -n tee $conf"
timeouts_off="sudo -n rm -f $conf"
attempts3="$deps;sleep 15;sudo -n apt-get update;$deps;sleep 45;sudo -n apt-get update;$deps"
mirrors_down="no apt mirror answered within 5s: azure.archive.test, archive.test, security.test"
install_run install-browsers.sh FRAMEWORK=playwright
install_check install-browsers-first-try 0 "$version;$probe;$timeouts_on;$deps;launch chromium;$timeouts_off" \
  "+install-browsers: chromium launches." "+Acquire::Retries \"1\";" "+Acquire::http::Timeout \"10\";" \
  "+Acquire::https::Timeout \"10\";" "-::warning" "-::error" "-::notice"
install_run install-browsers.sh FRAMEWORK=playwright STUB_DEPS_FAILS=2
install_check install-browsers-retries-apt 0 "$version;$probe;$timeouts_on;$attempts3;launch chromium;$timeouts_off" \
  "+attempt 1 of 3 failed; retrying in 15s, after apt-get update." \
  "+::notice title=Browser install::Installed chromium with the system packages on attempt 3 of 3." "-::warning"
install_run install-browsers.sh FRAMEWORK=playwright STUB_DEPS_FAILS=3
install_check install-browsers-goes-on-without-system-packages 0 \
  "$version;$probe;$timeouts_on;$attempts3;$plain;launch chromium;$timeouts_off" \
  "+::warning title=Browser install::chromium installed without the system packages (apt-get failed 3 times: an apt or network problem on the runner). The browsers launch, so the run goes on" \
  "-::error"
install_run install-browsers.sh FRAMEWORK=playwright STUB_DEPS_FAILS=3 STUB_LAUNCH_FAILS=chromium
install_check install-browsers-fails-when-chromium-cannot-launch 1 \
  "$version;$probe;$timeouts_on;$attempts3;$plain;launch chromium;$timeouts_off" \
  "+::error title=Browser install::chromium can't launch: its system packages couldn't be installed (apt-get failed 3 times). This is an apt or network problem on the runner, not a test failure; re-run the job." \
  "-::warning"
install_run install-browsers.sh FRAMEWORK=playwright STUB_UNREACHABLE=all
install_check install-browsers-skips-apt-when-the-mirrors-are-down 0 "$version;$probe;$plain;launch chromium" \
  "+install-browsers: $mirrors_down; skipping the system packages." \
  "+::warning title=Browser install::chromium installed without the system packages ($mirrors_down: an apt or network problem on the runner). The browsers launch, so the run goes on" \
  "-::error"
install_run install-browsers.sh FRAMEWORK=playwright STUB_UNREACHABLE=all STUB_LAUNCH_FAILS=chromium
install_check install-browsers-mirrors-down-and-chromium-cannot-launch 1 "$version;$probe;$plain;launch chromium" \
  "+::error title=Browser install::chromium can't launch: its system packages couldn't be installed ($mirrors_down). This is an apt or network problem on the runner, not a test failure; re-run the job."
install_run install-browsers.sh FRAMEWORK=playwright "STUB_UNREACHABLE=azure.archive.test archive.test"
install_check install-browsers-one-mirror-answering-is-enough 0 \
  "$version;$probe;$timeouts_on;$deps;launch chromium;$timeouts_off" "-skipping the system packages"
install_run install-browsers.sh FRAMEWORK=playwright APT_ETC="$work/install-no-apt"
install_check install-browsers-without-apt-sources 0 "$version;$plain;launch chromium" \
  "+install-browsers: no apt mirror is configured; skipping the system packages."
install_run install-browsers.sh FRAMEWORK=playwright APT_ETC="$work/install-old-apt" STUB_UNREACHABLE=all
install_check install-browsers-reads-sources-list 0 "$version;curl --max-time 5 http://old.test/ubuntu;$plain;launch chromium" \
  "+no apt mirror answered within 5s: old.test; skipping the system packages." "-commented.test"
install_run install-browsers.sh FRAMEWORK=playwright STUB_LAUNCH_FAILS=chromium
install_check install-browsers-launch-error-after-a-full-install 1 \
  "$version;$probe;$timeouts_on;$deps;launch chromium;$timeouts_off" \
  "+chromium can't launch, although the install with its system packages succeeded" "-apt or network problem"
install_run install-browsers.sh FRAMEWORK=playwright STUB_DEPS_FAILS=3 STUB_PLAIN_EXIT=1
install_check install-browsers-download-fails-too 1 "$version;$probe;$timeouts_on;$attempts3;$plain;$timeouts_off" \
  "+Couldn't install chromium: the system packages couldn't be installed (apt-get failed 3 times), and the browser download failed too. This is a network problem on the runner, not a test failure"
install_run install-browsers.sh FRAMEWORK=playwright "BROWSERS=webkit, chromium webkit"
install_check install-browsers-several 0 \
  "$version;$probe;$timeouts_on;npx --no -- playwright install --with-deps chromium webkit;launch chromium;launch webkit;$timeouts_off" \
  "+chromium launches." "+webkit launches."
install_run install-browsers.sh FRAMEWORK=cypress
install_check install-browsers-nothing-for-cypress 0 "" "+cypress installs no Playwright browsers; nothing to do."
install_run install-browsers.sh FRAMEWORK=playwright BROWSERS=chrome
install_check install-browsers-rejects-other-browsers 2 "" "+unsupported browser 'chrome' (chromium, firefox, webkit)"
install_run install-browsers.sh FRAMEWORK=playwright STUB_VERSION_EXIT=1
install_check install-browsers-needs-the-project-playwright 1 "$version" "+The project has no Playwright CLI"
install_run install-browsers.sh FRAMEWORK=playwright RUNNER_OS=Linux RUNNER_ARCH=X64 -- key
install_check install-browsers-cache-key 0 "$version" "+version=1.65.0" "+key=playwright-Linux-X64-1.65.0-chromium"
install_run install-browsers.sh FRAMEWORK=playwright RUNNER_OS=Linux RUNNER_ARCH=ARM64 PLAYWRIGHT_VERSION=1.66.0 \
  "BROWSERS=firefox chromium" -- key
install_check install-browsers-cache-key-pinned 0 "" "+key=playwright-Linux-ARM64-1.66.0-chromium-firefox"
install_run install-browsers.sh FRAMEWORK=playwright RUNNER_OS=Linux RUNNER_ARCH=X64 STUB_VERSION_EXIT=1 -- key
install_check install-browsers-no-cache-without-a-version 0 "$version" \
  "+::warning title=Browser install::Couldn't read the project's Playwright version, so the browsers aren't cached." \
  "-key=playwright"
# Every Playwright browser install in the workflows, framework configs, scripts and caller templates names its
# browsers: a bare `playwright install` installs all three, and with --with-deps WebKit's media packages too.
if python3 - "$root" > "$work/bare-install.log" 2>&1 <<'PY'
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
files = [*sorted((root / ".github" / "workflows").glob("*.yml")), *sorted((root / "frameworks").glob("*.json")),
         *sorted((root / "scripts").rglob("*.sh")), *sorted((root / "templates").glob("*.yml")),
         root / "tests" / "locator-probe" / "run.sh", root / "tests" / "playwright-healer" / "run.sh"]
named = re.compile(r'(chromium|firefox|webkit|"\$\{browsers\[@\]\}")(?![\w-])')
bad = []
for path in files:
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.lstrip().startswith("#"):
            continue
        for m in re.finditer(r"playwright\s+install(?!-deps)((?:\s+--?[\w-]+)*)\s*(\S*)", line):
            if not named.match(m.group(2)):
                bad.append(f"{path.relative_to(root).as_posix()}:{n}: {line.strip()}")
print("\n".join(bad) or "every browser install names its browsers")
sys.exit(1 if bad else 0)
PY
then
  ok "every-browser-install-names-its-browsers"
else
  bad "every-browser-install-names-its-browsers" "$(cat "$work/bare-install.log")"
fi
echo
echo "stage-agents.sh"
scratch="$work/scratch"
mkdir -p "$scratch"
git -C "$scratch" init -q
for engine in claude opencode; do
  if ! (cd "$scratch" && ENGINE="$engine" FRAMEWORK=playwright PLATFORM_DIR="$root" TEST_DIR=e2e \
        PLAYWRIGHT_MCP_VERSION=9.9.9 OPENCODE_MODEL=openrouter/test-model SKIP_MCP_WARMUP=1 \
        bash "$root/scripts/stage-agents.sh" > "$work/stage.log" 2>&1); then
    bad "$engine" "$(cat "$work/stage.log")"
    continue
  fi
  if python3 - "$root" "$scratch" "$engine" > "$work/stage.check" 2>&1 <<'PY'
import json
import pathlib
import re
import sys

root, scratch, engine = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
problems = []
METACHARACTERS = ("&", "|", ";", "`", "$", ">", "<", "\n")  # chaining, substitution, expansion, redirection
# @playwright/mcp's tools that run code in the server's Node.js process (browser_run_code_unsafe) or read local files
# into the page (browser_file_upload, browser_drop)
UNSAFE_BROWSER_TOOLS = ("browser_run_code_unsafe", "browser_file_upload", "browser_drop")


def expect(condition, message):
    if not condition:
        problems.append(message)


def read(path):
    return path.read_text(encoding="utf-8")


sources = sorted((root / "agents" / "common").glob("*.md")) + sorted((root / "agents" / "playwright").glob("*.md"))
exclude = read(scratch / ".git" / "info" / "exclude").splitlines()
for entry in ("/.claude/settings.json", "/.mcp.json", "/.opencode/", "/AGENTS.md", "/opencode.json", "/results/", "/PR_BODY.md"):
    expect(entry in exclude, f".git/info/exclude is missing {entry}")
if engine == "claude":
    for src in sources:
        dest = scratch / ".claude" / "agents" / src.name
        expect(dest.exists() and read(dest) == read(src), f"{dest.name} is not a copy of the platform agent")
    expect(read(scratch / ".claude" / "settings.json") == read(root / "settings" / "claude-settings.json"),
           ".claude/settings.json is not a copy of settings/claude-settings.json")
    deny = json.loads(read(root / "settings" / "claude-settings.json"))["permissions"]["deny"]
    for char in METACHARACTERS:  # deny rules win over allow rules in Claude Code, in any order
        expect(f"Bash(*{char}*)" in deny, f"claude-settings.json: no deny rule Bash(*{char!r}*)")
    # /proc/<pid>/environ shows a process's environment to every process of the same user: the Read rule covers
    # Read, Grep and Glob and the file commands Claude Code knows in Bash; the Bash rules every command naming /proc.
    for rule in ("Read(//proc/**)", "Bash(*/proc/*)", "Bash(* /proc)"):
        expect(rule in deny, f"claude-settings.json: no deny rule {rule}")
    # The browser server's tools that run code in its Node.js process or read local files: denied, so mcp__browser__*
    # in the agents' tools doesn't let them through.
    for tool in UNSAFE_BROWSER_TOOLS:
        expect(f"mcp__browser__{tool}" in deny, f"claude-settings.json: no deny rule mcp__browser__{tool}")
    # No agent's prompt relies on them; AGENT-RULES.md only says they are denied.
    for prompt in sorted((root / "agents").rglob("*.md")):
        for tool in UNSAFE_BROWSER_TOOLS:
            expect(tool not in read(prompt), f"{prompt.relative_to(root).as_posix()} names the denied {tool}")
    mcp = json.loads(read(scratch / ".mcp.json"))
    expect(mcp["mcpServers"]["browser"]["args"][0] == "@playwright/mcp@9.9.9", f".mcp.json is not pinned: {mcp}")
else:
    for src in sources:
        staged = read(scratch / ".opencode" / "agents" / src.name)
        head, _, body = staged[4:].partition("\n---\n\n")
        expect(body == read(src).split("\n---\n", 1)[1].lstrip("\n"), f"{src.name}: body differs from the platform agent")
        expect("mode: all" in head and 'model: "openrouter/test-model"' in head, f"{src.name}: mode/model missing")
        listed = {t.strip() for t in re.search(r"^tools:(.*)$", read(src), re.M).group(1).split(",")}
        # OpenCode applies the agent file's rules last, and the last match wins: the file may only switch tools off.
        expect("tools:" not in head and "permission:" in head, f"{src.name}: expected a permission map, no tools map")
        rules = head.split("permission:", 1)[-1]
        expect("allow" not in rules, f"{src.name}: the agent file must not allow anything: {rules.strip()}")
        for permission, tools in {"read": {"Read"}, "edit": {"Write", "Edit"}, "bash": {"Bash"}, "glob": {"Glob"},
                                  "grep": {"Grep"}}.items():
            expect((f'"{permission}": deny' in rules) == (not tools & listed),
                   f"{src.name}: {permission} must be {'left to opencode.json' if tools & listed else 'denied'}")
        expect('"webfetch": deny' in rules, f"{src.name}: webfetch must be denied")
        expect(('"browser_*": deny' in rules) == ("mcp__browser__*" not in listed),
               f"{src.name}: browser_* must be {'left to opencode.json' if 'mcp__browser__*' in listed else 'denied'}")
    expect(not (scratch / ".opencode" / "agent").exists(), "agents must be staged in .opencode/agents/, not .opencode/agent/")
    expect(read(scratch / "AGENTS.md") == read(root / "AGENT-RULES.md"), "AGENTS.md is not a copy of AGENT-RULES.md")
    config = json.loads(read(scratch / "opencode.json"))
    expect(config["mcp"]["browser"] == {"type": "local", "command": ["npx", "@playwright/mcp@9.9.9", "--headless"],
                                        "enabled": True}, f"opencode.json mcp: {config['mcp']}")
    permission = config["permission"]
    expect(permission["edit"].get("*") == "deny" and permission["edit"].get("e2e/**") == "allow",
           f"edit rules: {permission['edit']}")
    bash = permission["bash"]
    expect(list(bash)[0] == "*" and bash["*"] == "deny" and bash.get("npx playwright test *") == "allow"
           and bash.get("git push *") == "deny", f"bash rules: {bash}")
    last_allow = max(n for n, key in enumerate(bash) if bash[key] == "allow")
    for char in METACHARACTERS:  # the last matching rule wins in OpenCode: these must come after every allow rule
        expect(bash.get(f"*{char}*") == "deny" and list(bash).index(f"*{char}*") > last_allow,
               f"bash: *{char!r}* must be denied after every allow rule")
    # /proc/<pid>/environ shows a process's environment to every process of the same user. The read and glob rules
    # come after their catch-all, the bash rules after every allow rule (the last matching rule wins). OpenCode
    # matches a read rule against the path relative to the project directory (../../proc/self/environ), so the
    # pattern starts with "*", not "/".
    for key in ("read", "glob"):
        rules = permission.get(key) or {}
        order = list(rules) if isinstance(rules, dict) else []
        expect("*" in order and rules.get("*/proc/*") == "deny" and order.index("*/proc/*") > order.index("*"),
               f"{key}: */proc/* must be denied after the catch-all rule: {rules}")
    for pattern in ("*/proc/*", "* /proc"):
        expect(bash.get(pattern) == "deny" and list(bash).index(pattern) > last_allow,
               f"bash: {pattern} must be denied after every allow rule")
    expect(permission["webfetch"] == "deny", "webfetch must be denied")
    # OpenCode's default for paths outside the workspace is "ask", and `opencode run` rejects every such request,
    # which ends the run. A deny refuses the call and the agent carries on.
    expect(permission.get("external_directory") == "deny", "external_directory must be denied, not asked")
    # The browser server's tools that run code in its process or read local files, by OpenCode's <server>_<tool> names.
    # No agent file allows anything (above), so nothing comes after these denies.
    for tool in UNSAFE_BROWSER_TOOLS:
        expect(permission.get(f"browser_{tool}") == "deny", f"opencode.json: browser_{tool} must be denied")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
  then
    ok "$engine"
  else
    bad "$engine" "$(cat "$work/stage.check")"
  fi
done

echo
echo "stage-agents.sh, HEALER (Playwright's healer agent, from the stand-in tests/playwright-healer/fake_playwright.py)"
mkdir -p "$work/tmp"
pw_stage() {  # pw_stage <name> <engine> [VAR=value...]: stage-agents.sh in a fresh repository with the stand-in
  # Playwright CLI (none with pw_cli=0); sets $code, and $pw_repo, $work/pw-<name>.{log,calls,provenance.json} and
  # $work/pw-<name>.generator.json (GENERATOR_PROVENANCE)
  local name="$1" engine="$2"
  shift 2
  pw_repo="$work/pw-$name"
  rm -rf "$pw_repo" "$work/pw-$name.calls" "$work/pw-$name.provenance.json" "$work/pw-$name.generator.json"
  mkdir -p "$pw_repo"
  git -C "$pw_repo" init -q
  if [ "${pw_cli:-1}" = 1 ]; then
    mkdir -p "$pw_repo/node_modules/.bin"
    printf '#!/usr/bin/env bash\nexec python3 %q "$@"\n' "$root/tests/playwright-healer/fake_playwright.py" \
      > "$pw_repo/node_modules/.bin/playwright"
    chmod +x "$pw_repo/node_modules/.bin/playwright"
  fi
  set +e
  (cd "$pw_repo" && env ENGINE="$engine" FRAMEWORK=playwright PLATFORM_DIR="$root" TEST_DIR=e2e \
    PLAYWRIGHT_MCP_VERSION=9.9.9 OPENCODE_MODEL=openrouter/test-model SKIP_MCP_WARMUP=1 TMPDIR="$work/tmp" \
    FAKE_PLAYWRIGHT_LOG="$work/pw-$name.calls" HEALER_PROVENANCE="$work/pw-$name.provenance.json" \
    GENERATOR_PROVENANCE="$work/pw-$name.generator.json" "$@" \
    bash "$root/scripts/stage-agents.sh" > "$work/pw-$name.log" 2>&1)
  code=$?
  set -e
}
pw_check() {  # pw_check <name> <engine> <healer>: the staged repository $work/pw-<name>, checked in Python
  if python3 - "$root" "$work" "$1" "$2" "$3" > "$work/pw-check.log" 2>&1 <<'PY'
import hashlib
import json
import pathlib
import subprocess
import sys

root, work, name, engine, healer = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), *sys.argv[3:6]
repo = work / f"pw-{name}"
problems = []
HEALER_MCP = ["browser_console_messages", "browser_evaluate", "browser_generate_locator", "browser_network_request",
              "browser_network_requests", "browser_snapshot", "test_debug", "test_list", "test_run"]


def expect(condition, message):
    if not condition:
        problems.append(message)


def read(path):
    return pathlib.Path(path).read_text(encoding="utf-8")


def sha(path):
    return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()


calls_file = work / f"pw-{name}.calls"
calls = [json.loads(line) for line in read(calls_file).splitlines()] if calls_file.exists() else []
inits = [call for call in calls if call["args"][:1] == ["init-agents"]]
provenance = json.loads(read(work / f"pw-{name}.provenance.json"))
own = read(root / "agents" / "playwright" / "healer.md")
own_marker = own.split("\n---\n", 1)[1].strip().splitlines()[0]   # the first line of the platform healer's prompt
agent_dir = repo / (".claude/agents" if engine == "claude" else ".opencode/agents")
staged = sorted(agent_dir.glob("*.md"))
common = sorted((root / "agents" / "common").glob("*.md")) + sorted((root / "agents" / "playwright").glob("*.md"))
if healer == "playwright":
    # What the stand-in init-agents writes for this loop, written again here to compare with.
    expected = work / f"pw-expected-{engine}"
    expected.mkdir(exist_ok=True)
    subprocess.run([sys.executable, str(root / "tests/playwright-healer/fake_playwright.py"), "init-agents",
                    f"--loop={engine}"], cwd=expected, check=True, capture_output=True)
    # init-agents ran once, with the engine's loop, through the project's CLI, in a temporary folder outside the
    # repository that is gone afterwards; its seed test and specs/ never reached the repository.
    expect(len(inits) == 1 and inits[0]["args"] == ["init-agents", f"--loop={engine}"], f"init-agents calls: {inits}")
    folder = pathlib.Path(inits[0]["cwd"]).resolve() if inits else repo
    expect(repo.resolve() not in (folder, *folder.parents), f"init-agents ran inside the repository: {folder}")
    expect(not folder.exists(), f"init-agents' temporary folder is still there: {folder}")
    leaked = [p for p in ("seed.spec.ts", "specs", "tests/seed.spec.ts", "e2e/seed.spec.ts") if (repo / p).exists()]
    expect(not leaked, f"init-agents' files reached the repository: {leaked}")
    # Playwright's healer in place of the platform's; the platform's other agents as usual.
    expect(not (agent_dir / "healer.md").exists(), "the platform's healer.md was staged too")
    others = [src for src in common if src.name != "healer.md"]
    healer_file = agent_dir / "playwright-test-healer.md"
    expect(healer_file.exists(), "Playwright's healer was not staged")
    names = {p.name for p in staged}
    if engine == "claude":
        expect(names == {src.name for src in others} | {"playwright-test-healer.md"}, f"staged agents: {sorted(names)}")
        for src in others:
            expect(read(agent_dir / src.name) == read(src), f"{src.name} is not a copy of the platform agent")
        generated = read(expected / ".claude/agents/playwright-test-healer.md")
        expect(read(healer_file) == generated.replace("model: sonnet\n", ""),
               "the staged healer is not Playwright's file without its model line:\n" + read(healer_file))
        mcp = json.loads(read(repo / ".mcp.json"))
        want = json.loads(read(expected / ".mcp.json"))["mcpServers"]["playwright-test"]
        expect(mcp == {"mcpServers": {"playwright-test": want}}, f".mcp.json is not Playwright's server alone: {mcp}")
        expect("/.claude/agents/playwright-test-healer.md" in read(repo / ".git/info/exclude").splitlines(),
               ".git/info/exclude is missing the staged healer")
        sources = {".claude/agents/playwright-test-healer.md", ".mcp.json"}
        expect(any("model: sonnet" in change for change in provenance.get("changes", [])),
               f"the provenance doesn't list the removed model line: {provenance.get('changes')}")
    else:
        expect(names == {"triage.md", "pr-writer.md", "defect-reporter.md", "planner.md", "generator.md",
                         "playwright-test-healer.md"}, f"staged agents: {sorted(names)}")
        text = read(healer_file)
        head, _, body = text[4:].partition("\n---\n\n")
        expect(body == read(expected / ".opencode/prompts/playwright-test-healer.md"),
               "the staged healer's body is not Playwright's prompt file")
        lines = head.splitlines()
        expect(lines[:4] == ['description: "Stand-in for Playwright\'s playwright-test-healer"', "mode: all",
                             'model: "openrouter/test-model"', "permission:"], f"front matter: {lines[:4]}")
        # Its tools map as rules: what it doesn't list denied (bash, webfetch), then every tool of its MCP server, and
        # only the listed ones allowed again, after that deny. Its edit: true and write: true allow nothing.
        rules = [line.strip() for line in lines[4:]]
        expect(rules == ['"bash": deny', '"webfetch": deny', '"playwright-test_*": deny']
               + [f'"playwright-test_{tool}": allow' for tool in HEALER_MCP], f"permission rules: {rules}")
        config = json.loads(read(repo / "opencode.json"))
        want = json.loads(read(expected / "opencode.json"))["mcp"]["playwright-test"]
        expect(config["mcp"] == {"playwright-test": want}, f"opencode.json mcp is not Playwright's server alone: {config['mcp']}")
        shared = json.loads(read(root / "settings" / "opencode-permissions.json").replace("{TEST_DIR}", "e2e"))
        expect(config["permission"] == shared["permission"], "opencode.json's permission rules differ from the platform's")
        expect("tools" not in config and "agent" not in config, "Playwright's tools or agent map reached opencode.json")
        for path in staged:
            if path.name != "playwright-test-healer.md":
                rules = read(path).split("\n---\n", 1)[0]
                expect('"playwright-test_*": deny' in rules and "allow" not in rules,
                       f"{path.name} must deny Playwright's MCP tools and allow nothing")
        expect(read(repo / "AGENTS.md") == read(root / "AGENT-RULES.md"), "AGENTS.md is not a copy of AGENT-RULES.md")
        sources = {"opencode.json", ".opencode/prompts/playwright-test-healer.md"}
        expect(any("mode all" in change for change in provenance.get("changes", [])),
               f"the provenance doesn't list the changed mode: {provenance.get('changes')}")
    # Its provenance: the version, the command, the hash of each generated file it came from and of the staged file.
    pw = provenance.get("playwright") or {}
    expect(provenance.get("healer") == "playwright" and provenance.get("agent") == "playwright-test-healer"
           and provenance.get("engine") == engine, f"provenance: {provenance}")
    expect(pw.get("version") == "1.65.0" and pw.get("command") == f"playwright init-agents --loop={engine}",
           f"provenance: {pw}")
    expect(pw.get("files") == {rel: sha(expected / rel) for rel in sources}, f"provenance files: {pw.get('files')}")
    expect(provenance.get("sha256") == sha(healer_file), "provenance sha256 is not the staged healer's")
    expect("Playwright 1.65.0" in provenance.get("summary", ""), f"summary: {provenance.get('summary')}")
else:
    # The platform's healer, exactly as before: the stand-in Playwright was never called, nothing of Playwright's
    # was staged, and the MCP config holds the framework's browser server alone.
    expect(not calls, f"the project's Playwright was called: {calls}")
    expect((agent_dir / "healer.md").exists() and not (agent_dir / "playwright-test-healer.md").exists(),
           f"staged agents: {[p.name for p in staged]}")
    servers = (json.loads(read(repo / ".mcp.json"))["mcpServers"] if engine == "claude"
               else json.loads(read(repo / "opencode.json"))["mcp"])
    expect(list(servers) == ["browser"], f"MCP servers: {list(servers)}")
    expect(own_marker in read(agent_dir / "healer.md"), "the staged healer.md doesn't hold the platform's prompt")
    expect(provenance.get("healer") == "platform" and provenance.get("agent") == "healer"
           and provenance.get("source") == "agents/playwright/healer.md"
           and provenance.get("source_sha256") == sha(root / "agents/playwright/healer.md")
           and provenance.get("sha256") == sha(agent_dir / "healer.md") and "playwright" not in provenance,
           f"provenance: {provenance}")
    if engine == "claude":
        expect(provenance["sha256"] == provenance["source_sha256"], "the staged healer.md is not a copy")
# Nowhere does a staged agent hold the platform healer's prompt, unless it is the platform's healer.
for path in staged:
    if path.name != "healer.md":
        expect(own_marker not in read(path), f"{path.name} holds the platform healer's prompt")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
  then
    ok "$1"
  else
    bad "$1" "$(cat "$work/pw-check.log")"$'\n'"$(cat "$work/pw-$1.log")"
  fi
}
pw_fail() {  # pw_fail <name> <exit> <text>: the last pw_stage exited <exit>, said <text>, and staged nothing
  if [ "$code" -eq "$2" ] && grep -qF -- "$3" "$work/pw-$1.log" && [ ! -e "$pw_repo/.claude" ] \
      && [ ! -e "$pw_repo/.opencode" ] && [ ! -e "$pw_repo/.mcp.json" ] && [ ! -e "$pw_repo/opencode.json" ]; then
    ok "$1"
  else
    bad "$1" "exit $code (want $2), want the text: $3"$'\n'"$(cat "$work/pw-$1.log")"$'\n'"$(ls -A "$pw_repo")"
  fi
}
for engine in claude opencode; do
  pw_stage "default-$engine" "$engine"
  pw_check "default-$engine" "$engine" platform
  pw_stage "platform-$engine" "$engine" HEALER=platform
  if [ "$code" -eq 0 ] && diff -r -x .git "$work/pw-default-$engine" "$pw_repo" > "$work/pw-diff.log" \
      && diff "$work/pw-default-$engine/.git/info/exclude" "$pw_repo/.git/info/exclude" >> "$work/pw-diff.log" \
      && diff "$work/pw-default-$engine.provenance.json" "$work/pw-platform-$engine.provenance.json" >> "$work/pw-diff.log"; then
    ok "healer-platform-stages-the-same-as-the-default-$engine"
  else
    bad "healer-platform-stages-the-same-as-the-default-$engine" "exit $code"$'\n'"$(cat "$work/pw-diff.log" "$work/pw-platform-$engine.log")"
  fi
  pw_stage "playwright-$engine" "$engine" HEALER=playwright
  pw_check "playwright-$engine" "$engine" playwright
  pw_stage "no-healer-$engine" "$engine" HEALER=playwright FAKE_PLAYWRIGHT_BREAK=no-healer
  if [ "$engine" = claude ]; then
    pw_fail "no-healer-$engine" 1 "wrote no .claude/agents/playwright-test-healer.md"
  else
    pw_fail "no-healer-$engine" 1 "wrote no agent playwright-test-healer in opencode.json"
  fi
  pw_stage "other-server-$engine" "$engine" HEALER=playwright FAKE_PLAYWRIGHT_BREAK=other-server
  if [ "$engine" = claude ]; then
    pw_fail "other-server-$engine" 1 "MCP tools of other servers than playwright-test: mcp__browser__browser_navigate"
  else
    pw_fail "other-server-$engine" 1 "can't turn into an OpenCode permission: 'browser*browser_navigate'"
  fi
done
pw_stage init-agents-fails claude HEALER=playwright FAKE_PLAYWRIGHT_BREAK=fail
pw_fail init-agents-fails 1 "playwright init-agents --loop=claude failed (Playwright 1.65.0)"
pw_cli=0 pw_stage no-project-playwright claude HEALER=playwright
pw_fail no-project-playwright 2 "HEALER=playwright needs the project's Playwright"
pw_stage healer-playwright-needs-framework-playwright claude HEALER=playwright FRAMEWORK=cypress
pw_fail healer-playwright-needs-framework-playwright 2 "FRAMEWORK must be playwright, not 'cypress'"
pw_stage unknown-healer claude HEALER=copilot
pw_fail unknown-healer 2 "unknown HEALER 'copilot' (expected platform or playwright)"
if [ ! -s "$work/pw-healer-playwright-needs-framework-playwright.calls" ] && [ ! -s "$work/pw-unknown-healer.calls" ]; then
  ok "refused-healers-never-call-playwright"
else
  bad "refused-healers-never-call-playwright" "$(cat "$work"/pw-healer-playwright-needs-framework-playwright.calls "$work"/pw-unknown-healer.calls 2> /dev/null)"
fi

echo
echo "stage-agents.sh, GENERATOR (Playwright's planner and generator, from the same stand-in)"
gen_check() {  # gen_check <name> <engine> <generator>: the staged repository $work/pw-<name>, checked in Python
  if python3 - "$root" "$work" "$1" "$2" "$3" > "$work/gen-check.log" 2>&1 <<'PY'
import hashlib
import json
import pathlib
import subprocess
import sys

root, work, name, engine, generator = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), *sys.argv[3:6]
repo = work / f"pw-{name}"
problems = []
PLANNER_MCP = ["browser_click", "browser_close", "browser_console_messages", "browser_drag", "browser_evaluate",
               "browser_file_upload", "browser_handle_dialog", "browser_hover", "browser_navigate",
               "browser_navigate_back", "browser_network_request", "browser_network_requests", "browser_press_key",
               "browser_run_code_unsafe", "browser_select_option", "browser_snapshot", "browser_take_screenshot",
               "browser_type", "browser_wait_for", "planner_setup_page", "planner_save_plan"]
GENERATOR_MCP = ["browser_click", "browser_drag", "browser_evaluate", "browser_file_upload", "browser_handle_dialog",
                 "browser_hover", "browser_navigate", "browser_press_key", "browser_select_option", "browser_snapshot",
                 "browser_type", "browser_verify_element_visible", "browser_verify_list_visible",
                 "browser_verify_text_visible", "browser_verify_value", "browser_wait_for", "generator_read_log",
                 "generator_setup_page", "generator_write_test"]
UNSAFE = "browser_run_code_unsafe"


def expect(condition, message):
    if not condition:
        problems.append(message)


def read(path):
    return pathlib.Path(path).read_text(encoding="utf-8")


def sha(path):
    return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()


def first_line(path):  # the first line of an agent's prompt: a text only that prompt holds
    return read(path).split("\n---\n", 1)[1].strip().splitlines()[0]


calls_file = work / f"pw-{name}.calls"
calls = [json.loads(line) for line in read(calls_file).splitlines()] if calls_file.exists() else []
inits = [call for call in calls if call["args"][:1] == ["init-agents"]]
provenance = json.loads(read(work / f"pw-{name}.generator.json"))
rules = read(root / "AGENT-RULES.md")
own = {role: root / "agents" / "playwright" / f"{role}.md" for role in ("planner", "generator")}
own_markers = {role: first_line(path) for role, path in own.items()}
agent_dir = repo / (".claude/agents" if engine == "claude" else ".opencode/agents")
staged = sorted(agent_dir.glob("*.md"))
names = {p.name for p in staged}
others = sorted((root / "agents" / "common").glob("*.md")) + [root / "agents" / "playwright" / "healer.md"]
if generator == "playwright":
    expected = work / f"pw-expected-{engine}"   # what the stand-in init-agents writes for this loop
    expected.mkdir(exist_ok=True)
    subprocess.run([sys.executable, str(root / "tests/playwright-healer/fake_playwright.py"), "init-agents",
                    f"--loop={engine}"], cwd=expected, check=True, capture_output=True)
    # init-agents ran once, with the engine's loop, in a temporary folder outside the repository, gone afterwards.
    expect(len(inits) == 1 and inits[0]["args"] == ["init-agents", f"--loop={engine}"], f"init-agents calls: {inits}")
    folder = pathlib.Path(inits[0]["cwd"]).resolve() if inits else repo
    expect(repo.resolve() not in (folder, *folder.parents) and not folder.exists(),
           f"init-agents ran in {folder}, inside the repository or left behind")
    leaked = [p for p in ("seed.spec.ts", "specs", "tests/seed.spec.ts", "e2e/seed.spec.ts") if (repo / p).exists()]
    expect(not leaked, f"init-agents' files reached the repository: {leaked}")
    # Playwright's planner and generator in place of the platform's, and the platform's other agents as usual.
    expect(names == {src.name for src in others} | {"playwright-test-planner.md", "playwright-test-generator.md"},
           f"staged agents: {sorted(names)}")
    tools = {"planner": [t for t in PLANNER_MCP if t != UNSAFE], "generator": GENERATOR_MCP}
    files = {}
    for role in ("planner", "generator"):
        path = agent_dir / f"playwright-test-{role}.md"
        if engine == "claude":
            generated = read(expected / f".claude/agents/playwright-test-{role}.md")
            want = generated.replace("model: sonnet\n", "")
            if role == "planner":   # browser_run_code_unsafe out of its tools line
                want = want.replace(f", mcp__playwright-test__{UNSAFE}", "")
            expect(read(path) == want, f"the staged {role} is not Playwright's file without its model line"
                   + (" and browser_run_code_unsafe" if role == "planner" else "") + ":\n" + read(path))
            expect(f"/.claude/agents/playwright-test-{role}.md" in read(repo / ".git/info/exclude").splitlines(),
                   f".git/info/exclude is missing the staged {role}")
            files[f".claude/agents/playwright-test-{role}.md"] = sha(expected / f".claude/agents/playwright-test-{role}.md")
            want_tools = [f"mcp__playwright-test__{tool}" for tool in tools[role]]
        else:
            head, _, body = read(path)[4:].partition("\n---\n\n")
            expect(body == read(expected / f".opencode/prompts/playwright-test-{role}.md"),
                   f"the staged {role}'s body is not Playwright's prompt alone (no rules appended)")
            lines = head.splitlines()
            expect(lines[:4] == [f'description: "Stand-in for Playwright\'s playwright-test-{role}"', "mode: all",
                                 'model: "openrouter/test-model"', "permission:"], f"{role} front matter: {lines[:4]}")
            # Its tools map as rules: no edit or write tool and no shell, webfetch denied, every tool of its MCP server
            # denied and the listed ones allowed again, but browser_run_code_unsafe.
            got = [line.strip() for line in lines[4:]]
            expect(got == ['"edit": deny', '"bash": deny', '"webfetch": deny', '"playwright-test_*": deny']
                   + [f'"playwright-test_{tool}": allow' for tool in sorted(tools[role])],
                   f"{role} permission rules: {got}")
            files[f".opencode/prompts/playwright-test-{role}.md"] = sha(expected / f".opencode/prompts/playwright-test-{role}.md")
            want_tools = [f"playwright-test_{tool}" for tool in sorted(tools[role])]
        record = (provenance.get("agents") or {}).get(role) or {}
        expect(record.get("agent") == f"playwright-test-{role}" and record.get("sha256") == sha(path)
               and record.get("tools") == want_tools, f"provenance of the {role}: {record}")
        withheld = [UNSAFE] if role == "planner" else []
        expect(record.get("withheld") == withheld
               and any("withheld browser_run_code_unsafe" in c for c in record.get("changes", [])) == bool(withheld),
               f"provenance of the {role}: withheld {record.get('withheld')}, changes {record.get('changes')}")
    files[".mcp.json" if engine == "claude" else "opencode.json"] = sha(expected / (".mcp.json" if engine == "claude"
                                                                                   else "opencode.json"))
    if engine == "claude":
        mcp = json.loads(read(repo / ".mcp.json"))
        want = json.loads(read(expected / ".mcp.json"))["mcpServers"]["playwright-test"]
        expect(mcp == {"mcpServers": {"playwright-test": want}}, f".mcp.json is not Playwright's server alone: {mcp}")
        for src in others:
            expect(read(agent_dir / src.name) == read(src), f"{src.name} is not a copy of the platform agent")
    else:
        # No rules for every agent: AGENTS.md is empty, and the platform's agents have them at the end of their prompt.
        expect(read(repo / "AGENTS.md") == "", "AGENTS.md must be empty, so Playwright's agents get no rules")
        for src in others:
            body = read(agent_dir / src.name).split("\n---\n\n", 1)[1]
            want = read(src).split("\n---\n", 1)[1].lstrip("\n").rstrip("\n") + "\n\n" + rules
            expect(body == want, f"{src.name}: its prompt must end with AGENT-RULES.md")
            head = read(agent_dir / src.name).split("\n---\n", 1)[0]
            expect('"playwright-test_*": deny' in head and "allow" not in head,
                   f"{src.name} must deny Playwright's MCP tools and allow nothing")
        config = json.loads(read(repo / "opencode.json"))
        want = json.loads(read(expected / "opencode.json"))["mcp"]["playwright-test"]
        expect(config["mcp"] == {"playwright-test": want}, f"opencode.json mcp: {config['mcp']}")
        shared = json.loads(read(root / "settings" / "opencode-permissions.json").replace("{TEST_DIR}", "e2e"))
        expect(config["permission"] == shared["permission"], "opencode.json's permission rules differ from the platform's")
    pw = provenance.get("playwright") or {}
    expect(provenance.get("generator") == "playwright" and provenance.get("engine") == engine
           and provenance.get("rules") == "none", f"provenance: {provenance}")
    expect(pw.get("version") == "1.65.0" and pw.get("command") == f"playwright init-agents --loop={engine}"
           and pw.get("files") == files, f"provenance: {pw}")
    expect("Playwright 1.65.0" in provenance.get("summary", "") and "without the platform's rules" in provenance.get(
        "summary", ""), f"summary: {provenance.get('summary')}")
    # Neither the platform's planner nor its generator prompt reached a staged agent.
    for path in staged:
        for role, marker in own_markers.items():
            expect(marker not in read(path), f"{path.name} holds the platform {role}'s prompt")
else:
    # The platform's planner and generator, exactly as before: Playwright was never called, and the MCP config holds
    # the framework's browser server alone.
    expect(not calls, f"the project's Playwright was called: {calls}")
    expect({"planner.md", "generator.md"} <= names and not any(n.startswith("playwright-test-") for n in names),
           f"staged agents: {sorted(names)}")
    servers = (json.loads(read(repo / ".mcp.json"))["mcpServers"] if engine == "claude"
               else json.loads(read(repo / "opencode.json"))["mcp"])
    expect(list(servers) == ["browser"], f"MCP servers: {list(servers)}")
    for role, marker in own_markers.items():
        expect(marker in read(agent_dir / f"{role}.md"), f"the staged {role}.md doesn't hold the platform's prompt")
        record = (provenance.get("agents") or {}).get(role) or {}
        expect(record.get("agent") == role and record.get("source") == f"agents/playwright/{role}.md"
               and record.get("source_sha256") == sha(own[role]) and record.get("sha256") == sha(agent_dir / f"{role}.md"),
               f"provenance of the {role}: {record}")
    expect(provenance.get("generator") == "platform" and provenance.get("rules") == "AGENT-RULES.md"
           and "playwright" not in provenance, f"provenance: {provenance}")
    if engine == "opencode":
        expect(read(repo / "AGENTS.md") == rules, "AGENTS.md is not a copy of AGENT-RULES.md")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
  then
    ok "$1"
  else
    bad "$1" "$(cat "$work/gen-check.log")"$'\n'"$(cat "$work/pw-$1.log")"
  fi
}
for engine in claude opencode; do
  pw_stage "gen-platform-$engine" "$engine" GENERATOR=platform
  gen_check "gen-platform-$engine" "$engine" platform
  if [ "$code" -eq 0 ] && diff -r -x .git "$work/pw-default-$engine" "$pw_repo" > "$work/pw-diff.log" \
      && diff "$work/pw-default-$engine/.git/info/exclude" "$pw_repo/.git/info/exclude" >> "$work/pw-diff.log" \
      && diff "$work/pw-default-$engine.generator.json" "$work/pw-gen-platform-$engine.generator.json" >> "$work/pw-diff.log"; then
    ok "generator-platform-stages-the-same-as-the-default-$engine"
  else
    bad "generator-platform-stages-the-same-as-the-default-$engine" "exit $code"$'\n'"$(cat "$work/pw-diff.log" "$work/pw-gen-platform-$engine.log")"
  fi
  pw_stage "gen-playwright-$engine" "$engine" GENERATOR=playwright
  gen_check "gen-playwright-$engine" "$engine" playwright
  pw_stage "no-generator-$engine" "$engine" GENERATOR=playwright FAKE_PLAYWRIGHT_BREAK=no-generator
  if [ "$engine" = claude ]; then
    pw_fail "no-generator-$engine" 1 "wrote no .claude/agents/playwright-test-generator.md"
  else
    pw_fail "no-generator-$engine" 1 "wrote no agent playwright-test-generator in opencode.json"
  fi
  pw_stage "other-server-planner-$engine" "$engine" GENERATOR=playwright FAKE_PLAYWRIGHT_BREAK=other-server-planner
  if [ "$engine" = claude ]; then
    pw_fail "other-server-planner-$engine" 1 "wrote a planner with MCP tools of other servers than playwright-test: mcp__browser__browser_navigate"
  else
    pw_fail "other-server-planner-$engine" 1 "wrote a planner tool the platform can't turn into an OpenCode permission: 'browser*browser_navigate'"
  fi
done
pw_stage generator-playwright-needs-framework-playwright claude GENERATOR=playwright FRAMEWORK=cypress
pw_fail generator-playwright-needs-framework-playwright 2 "GENERATOR=playwright stages Playwright's own planner and generator agents, so FRAMEWORK must be playwright, not 'cypress'"
pw_cli=0 pw_stage generator-without-project-playwright claude GENERATOR=playwright
pw_fail generator-without-project-playwright 2 "GENERATOR=playwright needs the project's Playwright"
pw_stage unknown-generator claude GENERATOR=copilot
pw_fail unknown-generator 2 "unknown GENERATOR 'copilot' (expected platform or playwright)"
# Both at once (no workflow sets both): Playwright's three agents in place of the platform's, one init-agents run,
# and on opencode the rules still for Playwright's healer, at the end of its prompt, but not for the planner and
# generator.
pw_stage healer-and-generator-playwright opencode HEALER=playwright GENERATOR=playwright
if [ "$code" -eq 0 ] && python3 - "$pw_repo" "$root/AGENT-RULES.md" "$work/pw-healer-and-generator-playwright.calls" \
    > "$work/pw-both.log" 2>&1 <<'PY'
import json
import pathlib
import sys

repo, rules, calls = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"), sys.argv[3]
agents = repo / ".opencode/agents"
names = sorted(p.name for p in agents.glob("*.md"))
problems = []
if names != ["defect-reporter.md", "playwright-test-generator.md", "playwright-test-healer.md",
             "playwright-test-planner.md", "pr-writer.md", "triage.md"]:
    problems.append(f"staged agents: {names}")
if not (agents / "playwright-test-healer.md").read_text(encoding="utf-8").endswith(rules):
    problems.append("Playwright's healer must still get AGENT-RULES.md")
for name in ("playwright-test-planner.md", "playwright-test-generator.md"):
    if "Agentic QA Platform: shared agent rules" in (agents / name).read_text(encoding="utf-8"):
        problems.append(f"{name} got AGENT-RULES.md")
if (repo / "AGENTS.md").read_text(encoding="utf-8"):
    problems.append("AGENTS.md isn't empty")
inits = [line for line in open(calls, encoding="utf-8") if '"init-agents"' in line]
if len(inits) != 1:
    problems.append(f"init-agents ran {len(inits)} times")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "healer-and-generator-playwright"
else
  bad "healer-and-generator-playwright" "exit $code"$'\n'"$(cat "$work/pw-both.log" "$work/pw-healer-and-generator-playwright.log")"
fi

echo
echo "run-agent.sh"
bin="$work/bin"
mkdir -p "$bin"
for stub in claude opencode; do
  cat > "$bin/$stub" <<'STUB'
#!/usr/bin/env bash
# Test stub: record the arguments, one per line, and optionally write the expected output file.
printf '%s\n' "$@" > "$STUB_ARGS"
if [ "${STUB_WRITE:-1}" = 1 ] && [ -n "${EXPECTED_OUTPUT:-}" ]; then
  mkdir -p "$(dirname "$EXPECTED_OUTPUT")"
  printf '{}\n' > "$EXPECTED_OUTPUT"
fi
exit "${STUB_EXIT:-0}"
STUB
  chmod +x "$bin/$stub"
done
run_case() {  # run_case <name> <expected exit> <expected args, joined with spaces, or -> <VAR=value>...
  # Runs in $scratch, or in $run_dir when set.
  local name="$1" want_code="$2" want_args="$3" code
  shift 3
  rm -f "$work/args.txt"
  set +e
  (cd "${run_dir:-$scratch}" && env PATH="$bin:$PATH" STUB_ARGS="$work/args.txt" PLATFORM_DIR="$root" PROMPT="Do the task." "$@" \
    bash "$root/scripts/run-agent.sh" > "$work/run.log" 2>&1)
  code=$?
  set -e
  local got_args=""
  if [ -f "$work/args.txt" ]; then got_args="$(tr '\n' ' ' < "$work/args.txt")"; got_args="${got_args% }"; fi
  if [ "$code" -eq "$want_code" ] && { [ "$want_args" = "-" ] || [ "$got_args" = "$want_args" ]; }; then
    ok "$name"
  else
    bad "$name" "exit $code (want $want_code)"$'\n'"args: $got_args"$'\n'"want: $want_args"$'\n'"$(cat "$work/run.log")"
  fi
}
run_case claude-browser-agent 0 \
  "-p Do the task. --agent triage --append-system-prompt-file $root/AGENT-RULES.md --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task,mcp__browser__* --mcp-config .mcp.json --strict-mcp-config --permission-mode dontAsk --max-turns 7" \
  ENGINE=claude AGENT=triage MAX_TURNS=7 EXPECTED_OUTPUT=results/triage.json
run_case claude-agent-without-mcp 0 \
  "-p Do the task. --agent pr-writer --append-system-prompt-file $root/AGENT-RULES.md --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task --strict-mcp-config --permission-mode dontAsk --max-turns 20" \
  ENGINE=claude AGENT=pr-writer MAX_TURNS=20 EXPECTED_OUTPUT=PR_BODY.md
run_case opencode-agent 0 \
  "run --agent triage --model openrouter/test-model Do the task." \
  ENGINE=opencode AGENT=triage MAX_TURNS=7 OPENCODE_MODEL=openrouter/test-model EXPECTED_OUTPUT=results/triage.json
# Playwright's healer (HEALER=playwright), as the heal job runs it: each tool of its MCP server that it lists is
# allowed by name, and only then does it get .mcp.json (Playwright's server alone, see above).
pw_tools="mcp__playwright-test__browser_console_messages,mcp__playwright-test__browser_evaluate"
pw_tools+=",mcp__playwright-test__browser_generate_locator,mcp__playwright-test__browser_network_request"
pw_tools+=",mcp__playwright-test__browser_network_requests,mcp__playwright-test__browser_snapshot"
pw_tools+=",mcp__playwright-test__test_debug,mcp__playwright-test__test_list,mcp__playwright-test__test_run"
run_dir="$work/pw-playwright-claude" run_case claude-playwright-healer 0 \
  "-p Do the task. --agent playwright-test-healer --append-system-prompt-file $root/AGENT-RULES.md --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task,$pw_tools --mcp-config .mcp.json --strict-mcp-config --permission-mode dontAsk --max-turns 40" \
  ENGINE=claude AGENT=playwright-test-healer MCP_SERVER=playwright-test MAX_TURNS=40 EXPECTED_OUTPUT=results/heal-report.json
run_dir="$work/pw-playwright-claude" run_case claude-playwright-healer-without-its-server 0 \
  "-p Do the task. --agent playwright-test-healer --append-system-prompt-file $root/AGENT-RULES.md --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task --strict-mcp-config --permission-mode dontAsk --max-turns 40" \
  ENGINE=claude AGENT=playwright-test-healer MCP_SERVER=browser MAX_TURNS=40 EXPECTED_OUTPUT=results/heal-report.json
run_dir="$work/pw-playwright-opencode" run_case opencode-playwright-healer 0 \
  "run --agent playwright-test-healer --model openrouter/test-model Do the task." \
  ENGINE=opencode AGENT=playwright-test-healer MAX_TURNS=40 OPENCODE_MODEL=openrouter/test-model EXPECTED_OUTPUT=results/heal-report.json
run_dir="$work/pw-playwright-claude" run_case platform-healer-not-staged-with-healer-playwright 2 - \
  ENGINE=claude AGENT=healer MAX_TURNS=40 EXPECTED_OUTPUT=results/heal-report.json
# Playwright's planner and generator (GENERATOR=playwright), as the generate job runs them: the tools of their MCP
# server that they list, by name (the planner's without the withheld browser_run_code_unsafe), and with
# AGENT_RULES=none no AGENT-RULES.md.
planner_tools="" generator_tools=""
for tool in browser_click browser_close browser_console_messages browser_drag browser_evaluate browser_file_upload \
    browser_handle_dialog browser_hover browser_navigate browser_navigate_back browser_network_request \
    browser_network_requests browser_press_key browser_select_option browser_snapshot browser_take_screenshot \
    browser_type browser_wait_for planner_setup_page planner_save_plan; do
  planner_tools+=",mcp__playwright-test__$tool"
done
for tool in browser_click browser_drag browser_evaluate browser_file_upload browser_handle_dialog browser_hover \
    browser_navigate browser_press_key browser_select_option browser_snapshot browser_type \
    browser_verify_element_visible browser_verify_list_visible browser_verify_text_visible browser_verify_value \
    browser_wait_for generator_read_log generator_setup_page generator_write_test; do
  generator_tools+=",mcp__playwright-test__$tool"
done
run_dir="$work/pw-gen-playwright-claude" run_case claude-playwright-planner 0 \
  "-p Do the task. --agent playwright-test-planner --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task$planner_tools --mcp-config .mcp.json --strict-mcp-config --permission-mode dontAsk --max-turns 20" \
  ENGINE=claude AGENT=playwright-test-planner MCP_SERVER=playwright-test AGENT_RULES=none MAX_TURNS=20 EXPECTED_OUTPUT=results/plan.md
run_dir="$work/pw-gen-playwright-claude" run_case claude-playwright-generator 0 \
  "-p Do the task. --agent playwright-test-generator --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task$generator_tools --mcp-config .mcp.json --strict-mcp-config --permission-mode dontAsk --max-turns 80" \
  ENGINE=claude AGENT=playwright-test-generator MCP_SERVER=playwright-test AGENT_RULES=none MAX_TURNS=80
run_dir="$work/pw-gen-playwright-claude" run_case claude-pr-writer-with-generator-playwright 0 \
  "-p Do the task. --agent pr-writer --append-system-prompt-file $root/AGENT-RULES.md --settings $root/settings/claude-settings.json --allowedTools Read,Edit,Write,Glob,Grep,Agent,Task --strict-mcp-config --permission-mode dontAsk --max-turns 20" \
  ENGINE=claude AGENT=pr-writer AGENT_RULES=platform MAX_TURNS=20 EXPECTED_OUTPUT=PR_BODY.md
run_dir="$work/pw-gen-playwright-opencode" run_case opencode-playwright-planner 0 \
  "run --agent playwright-test-planner --model openrouter/test-model Do the task." \
  ENGINE=opencode AGENT=playwright-test-planner AGENT_RULES=none MAX_TURNS=20 OPENCODE_MODEL=openrouter/test-model EXPECTED_OUTPUT=results/plan.md
run_dir="$work/pw-gen-playwright-claude" run_case platform-planner-not-staged-with-generator-playwright 2 - \
  ENGINE=claude AGENT=planner MAX_TURNS=20 EXPECTED_OUTPUT=results/plan.md
run_dir="$work/pw-default-opencode" run_case opencode-no-rules-needs-an-empty-agents-md 2 - \
  ENGINE=opencode AGENT=planner AGENT_RULES=none MAX_TURNS=20 EXPECTED_OUTPUT=results/plan.md
run_case unknown-agent-rules-fails 2 - ENGINE=claude AGENT=triage AGENT_RULES=some MAX_TURNS=7
run_case missing-output-fails 1 - ENGINE=claude AGENT=triage MAX_TURNS=7 EXPECTED_OUTPUT=results/triage.json STUB_WRITE=0
run_case early-stop-with-output-passes 0 - ENGINE=opencode AGENT=healer MAX_TURNS=7 EXPECTED_OUTPUT=results/heal-report.json STUB_EXIT=3
run_case unknown-engine-fails 2 - ENGINE=gemini AGENT=triage MAX_TURNS=7

echo
echo "test-and-heal.yml, healer input (platform by default; playwright changes the heal job's healer only)"
if python3 - "$root/.github/workflows/test-and-heal.yml" > "$work/healer-input.log" 2>&1 <<'PY'
import sys

import yaml

workflow = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
problems = []


def expect(condition, message):
    if not condition:
        problems.append(message)


inputs = (workflow.get("on") or workflow.get(True))["workflow_call"]["inputs"]   # YAML 1.1 reads `on` as true
expect(inputs.get("healer", {}).get("default") == "platform" and inputs["healer"].get("type") == "string",
       f"the healer input must be a string, default platform: {inputs.get('healer')}")
jobs = workflow["jobs"]
check = next((s for s in jobs["test"]["steps"] if s.get("name") == "Check the healer input"), {})
expect(jobs["test"]["steps"][0] is check and "playwright)" in check.get("run", "") and "platform)" in check.get("run", ""),
       "the test job must check the healer input first")
heal = jobs["heal"]
expect(heal.get("env", {}).get("HEALER") == "${{ inputs.healer }}", "the heal job must pass the input on as HEALER")
step = next((s for s in heal["steps"] if s.get("id") == "heal"), {})
env = step.get("env", {})
expect(env.get("AGENT") == "${{ inputs.healer == 'playwright' && 'playwright-test-healer' || 'healer' }}",
       f"heal step AGENT: {env.get('AGENT')}")
expect(env.get("MCP_SERVER") == "${{ inputs.healer == 'playwright' && 'playwright-test' || needs.config.outputs.mcp }}",
       f"heal step MCP_SERVER: {env.get('MCP_SERVER')}")
expect(env.get("PROMPT", "").startswith("Heal the SELECTOR_DRIFT items in results/triage.json (ignore every other "
                                         "classification) and write results/heal-report.json as described in your "
                                         "instructions."), "the platform healer's task changed")
expect("results/heal-report.json" in env.get("PLAYWRIGHT_HEALER_PROMPT", "")
       and env.get("PLAYWRIGHT_HEALER_PROMPT", "").startswith("Heal the SELECTOR_DRIFT items in results/triage.json "
                                                               "(ignore every other classification)."),
       "Playwright's healer must get the same task, and what goes in results/heal-report.json")
expect('if [ "$HEALER" = playwright ]; then PROMPT="$PLAYWRIGHT_HEALER_PROMPT"; fi' in step.get("run", ""),
       "only healer playwright may swap the task")
stage = next((s for s in heal["steps"] if s.get("id") == "stage"), {})
expect("HEALER_PROVENANCE" in stage.get("env", {}) and "provenance=" in stage.get("run", ""),
       "the staging step must keep the healer's provenance as its output")
summary = next((s for s in heal["steps"] if s.get("name") == "Job summary"), {})
expect("results/provenance.json" in summary.get("run", ""), "the job summary must write results/provenance.json")
# Triage, the defect reports and the verdict are the same for both healers.
for name, job in jobs.items():
    if name not in ("test", "heal"):
        text = yaml.safe_dump(job)
        expect("inputs.healer" not in text and "HEALER" not in text, f"job {name} must not depend on the healer")
expect(sum("inputs.healer" in yaml.safe_dump(s) for s in jobs["test"]["steps"]) == 1,
       "in the test job, only the input check may read the healer input")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "healer-input-wiring"
else
  bad "healer-input-wiring" "$(cat "$work/healer-input.log")"
fi

echo
echo "generate-tests.yml, generator input (platform by default; playwright changes the planner and generator only)"
if python3 - "$root/.github/workflows/generate-tests.yml" "$root/.github/workflows/test-and-heal.yml" \
    > "$work/generator-input.log" 2>&1 <<'PY'
import sys

import yaml

workflow = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
problems = []


def expect(condition, message):
    if not condition:
        problems.append(message)


inputs = (workflow.get("on") or workflow.get(True))["workflow_call"]["inputs"]   # YAML 1.1 reads `on` as true
expect(inputs.get("generator", {}).get("default") == "platform" and inputs["generator"].get("type") == "string",
       f"the generator input must be a string, default platform: {inputs.get('generator')}")
job = workflow["jobs"]["generate"]
expect(job.get("env", {}).get("GENERATOR") == "${{ inputs.generator }}", "the job must pass the input on as GENERATOR")
steps = job["steps"]
names = [step.get("name") for step in steps]


def step(name):
    return next((s for s in steps if s.get("name") == name), {})


check = step("Check the generator input")
expect(steps[0] is check and "playwright)" in check.get("run", "") and "platform)" in check.get("run", "")
       and "FRAMEWORK" in check.get("run", ""), "the job must check the generator input first")
stage = next((s for s in steps if s.get("id") == "stage"), {})
expect("GENERATOR_PROVENANCE" in stage.get("env", {}) and "provenance=" in stage.get("run", ""),
       "the staging step must keep the provenance as its output")
plan, generate = step("Plan (planner agent)"), step("Generate tests (generator agent)")
record, files = step("Record the repository before Playwright's agents"), step("Check what Playwright's agents changed")
for name, s, script in (("record", record, "playwright-agent-files.sh\" record"),
                        ("check", files, "playwright-agent-files.sh\" check")):
    expect(s.get("if") == "inputs.generator == 'playwright'" and script in s.get("run", ""),
           f"the {name} step of scripts/playwright-agent-files.sh must run with generator playwright only: {s}")
# Order: the app for the agents, the record, the planner, the generator, the check, then the app with APP_ENV.
order = [names.index(n) if n in names else -1 for n in (
    "Start the app for the agents", "Record the repository before Playwright's agents", "Plan (planner agent)",
    "Generate tests (generator agent)", "Check what Playwright's agents changed",
    "Start the app for the test run (with APP_ENV)", "Open pull request")]
expect(-1 not in order and order == sorted(order), f"step order: {order}")
for s, role, agent, prompt in ((plan, "planner", "playwright-test-planner",
                                "Read spec.md and write results/plan.md as described in your instructions."),
                               (generate, "generator", "playwright-test-generator",
                                "Implement the scenarios in results/plan.md as tests in")):
    env = s.get("env", {})
    expect(env.get("AGENT") == f"${{{{ inputs.generator == 'playwright' && '{agent}' || '{role}' }}}}",
           f"{role} AGENT: {env.get('AGENT')}")
    expect(env.get("MCP_SERVER") == "${{ inputs.generator == 'playwright' && 'playwright-test' || needs.config.outputs.mcp }}",
           f"{role} MCP_SERVER: {env.get('MCP_SERVER')}")
    expect(env.get("AGENT_RULES") == "${{ inputs.generator == 'playwright' && 'none' || 'platform' }}",
           f"{role} AGENT_RULES: {env.get('AGENT_RULES')}")
    expect(env.get("PROMPT", "").startswith(prompt), f"the platform {role}'s task changed: {env.get('PROMPT')}")
    theirs = env.get(f"PLAYWRIGHT_{role.upper()}_PROMPT", "")
    # Their task: the spec's plan or the plan's tests, the app and the test directory, and how to save their work, but
    # none of the platform's conventions (the framework config) or rules.
    expect(theirs and ".agentic-qa" not in theirs and "${{ env.TEST_DIR }}" in theirs and "app_url" in theirs,
           f"Playwright's {role} task: {theirs}")
    expect(f'if [ "$GENERATOR" = playwright ]; then PROMPT="$PLAYWRIGHT_{role.upper()}_PROMPT"; fi' in s.get("run", ""),
           f"only generator playwright may swap the {role}'s task")
expect("spec.md" in plan.get("env", {}).get("PLAYWRIGHT_PLANNER_PROMPT", "")
       and "planner_save_plan, fileName results/plan.md" in plan.get("env", {}).get("PLAYWRIGHT_PLANNER_PROMPT", ""),
       "Playwright's planner must read spec.md and save its plan to results/plan.md")
expect(plan.get("env", {}).get("EXPECTED_OUTPUT") == "results/plan.md", "the planner must still have to write the plan")
expect("results/plan.md" in generate.get("env", {}).get("PLAYWRIGHT_GENERATOR_PROMPT", "")
       and "generator_write_test" in generate.get("env", {}).get("PLAYWRIGHT_GENERATOR_PROMPT", ""),
       "Playwright's generator must implement results/plan.md with generator_write_test")
summary = step("Job summary")
expect("results/provenance.json" in summary.get("run", "") and "steps.stage.outputs.provenance" in str(summary.get("env")),
       "the job summary must write results/provenance.json from the staging step's output")
# Nothing else depends on the generator, and test-and-heal.yml doesn't know it.
for s in steps:
    if s not in (check, record, plan, generate, files, summary):
        expect("inputs.generator" not in yaml.safe_dump(s) and "GENERATOR" not in str(s.get("run", "")).replace(
            "GENERATOR_PROVENANCE", ""), f"step {s.get('name')} must not depend on the generator")
heal = open(sys.argv[2], encoding="utf-8").read()
expect("inputs.generator" not in heal and "GENERATOR" not in heal, "test-and-heal.yml must not depend on the generator")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "generator-input-wiring"
else
  bad "generator-input-wiring" "$(cat "$work/generator-input.log")"
fi

echo
echo "test-and-heal.yml, heal_label input (auto-heal by default; a label of the caller's own for its heal pull requests)"
if python3 - "$root/.github/workflows/test-and-heal.yml" > "$work/heal-label-wiring.log" 2>&1 <<'PY'
import sys

import yaml

workflow = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
problems = []


def expect(condition, message):
    if not condition:
        problems.append(message)


LABEL = "${{ inputs.heal_label || 'auto-heal' }}"   # the value every step uses: an empty input counts as left out
inputs = (workflow.get("on") or workflow.get(True))["workflow_call"]["inputs"]   # YAML 1.1 reads `on` as true
declared = inputs.get("heal_label") or {}
expect(declared.get("type") == "string" and declared.get("default") == "auto-heal" and not declared.get("required"),
       f"the heal_label input must be an optional string, default auto-heal: {declared}")
jobs = workflow["jobs"]
steps = jobs["test"]["steps"]
check = next((s for s in steps if s.get("name") == "Check the heal label"), {})
checkout = next((n for n, s in enumerate(steps) if str(s.get("uses", "")).startswith("actions/checkout@")), -1)
expect(len(steps) > 1 and steps[1] is check and checkout > 1,
       "the test job must check the heal label in its second step, before the checkout")
expect("if" not in check and check.get("env", {}).get("HEAL_LABEL") == LABEL,
       f"the check must always run, on the value every step uses: {check.get('if')}, {check.get('env')}")
# Byte by byte, whatever the runner's locale: in some locales [a-z] also matches capital letters.
expect('label_ok() ( LC_ALL=C; [[ "$1" =~ ^[a-z0-9][a-z0-9-]{0,49}$ ]] )' in check.get("run", "")
       and 'label_ok "$HEAL_LABEL" || {' in check.get("run", ""),
       "the check must compare the label with LC_ALL=C set inside the function that compares")
heal = jobs["heal"]
expect(heal.get("env", {}).get("HEAL_LABEL") == LABEL, f"the heal job's HEAL_LABEL: {heal.get('env', {}).get('HEAL_LABEL')}")
search = next((s for s in heal["steps"] if s.get("id") == "existing"), {})
expect(search.get("name") == "Look for an open auto-heal pull request"
       and search.get("if") == "steps.changes.outputs.changed == 'true'"
       and search.get("env") == {"GH_TOKEN": "${{ github.token }}"},
       f"the search must keep its name, its if and its token: {search.get('name')}, {search.get('if')}, {search.get('env')}")
expect('--label "$HEAL_LABEL"' in search.get("run", "") and "auto-heal" not in search.get("run", ""),
       "the search must ask for $HEAL_LABEL and name no label itself")
# The label check: right after the platform checkout, so before anything is installed and before any agent runs, and
# only for a label other than auto-heal. Once it has failed, no step that opens, updates or comments on a pull request
# may run: none of them may ask for a status function that is true after a failure.
names = [s.get("name") for s in heal["steps"]]
exists = next((s for s in heal["steps"] if s.get("name") == "Check that the heal label exists"), {})
expect("Check the platform checkout" in names and exists in heal["steps"]
       and heal["steps"].index(exists) == names.index("Check the platform checkout") + 1,
       f"the label check must come right after 'Check the platform checkout': {names[:6]}")
expect(exists.get("if") == "(inputs.heal_label || 'auto-heal') != 'auto-heal'",
       f"the label check must run only for a label other than auto-heal: {exists.get('if')}")
expect(exists.get("env") == {"GH_TOKEN": "${{ github.token }}"} and not exists.get("continue-on-error"),
       f"the label check needs its token and must stop the job when it fails: {exists.get('env')}, "
       f"continue-on-error: {exists.get('continue-on-error')}")
later = heal["steps"][heal["steps"].index(exists) + 1:] if exists in heal["steps"] else []
touching = [s for s in later
            if str(s.get("uses", "")).startswith("peter-evans/create-pull-request@") or "gh pr " in str(s.get("run", ""))]
expect(any(s.get("id") == "pr" for s in touching)
       and not [s for s in touching if any(f in str(s.get("if", "")) for f in ("always()", "failure()", "cancelled()"))],
       "after a failed label check no step may open, update or comment on a pull request: "
       f"{[(s.get('name'), s.get('if')) for s in touching]}")
# gh label: the check only. The heal job creates no label, and no other step reads the repository's labels.
labels_named = [f"{name}: {s.get('name')}" for name, job in jobs.items() for s in job.get("steps") or []
                if "gh label" in str(s.get("run", ""))]
expect(labels_named == ["heal: Check that the heal label exists"],
       f"only the label check may run gh label: {labels_named}")
# The pull-request step as a whole: as it was before the input, but for its branch and its label.
pull_request = next((s for s in heal["steps"] if s.get("id") == "pr"), {})
expect(pull_request == {
    "name": "Open or update pull request",
    "id": "pr",
    "if": "steps.changes.outputs.changed == 'true'",
    "uses": "peter-evans/create-pull-request@5f6978faf089d4d20b00c7766989d076bb2fc7f1",
    "with": {
        "branch": "${{ steps.existing.outputs.branch || format('{0}/{1}', inputs.heal_label || 'auto-heal', github.run_id) }}",
        "labels": LABEL,
        # The rest as it was before the input:
        "base": "${{ github.head_ref || github.ref_name }}",
        "title": "Auto-heal: repair failing tests",
        "body-path": "PR_BODY.md",
        "commit-message": "test: auto-heal failing tests (run ${{ github.run_id }})",
        "delete-branch": True,
        "draft": "${{ steps.locator_check.outputs.draft == 'true' && 'always-true' || 'false' }}"},
}, f"the pull-request step must be as it was before the input, but for its branch and its label: {pull_request}")
comment = next((s for s in heal["steps"] if s.get("name") == "Comment on the updated pull request"), {})
expect(comment == {
    "name": "Comment on the updated pull request",
    "if": "steps.existing.outputs.number != '' && steps.pr.outputs.pull-request-operation == 'updated'",
    "env": {"GH_TOKEN": "${{ github.token }}", "NUMBER": "${{ steps.existing.outputs.number }}",
            "RUN_URL": "${{ github.server_url }}/${{ github.repository }}/actions/runs/${{ github.run_id }}"},
    "run": '{\n  echo "### Auto-heal run pushed to this pull request"\n  echo\n'
           '  echo "Workflow run: $RUN_URL (engine: $ENGINE)"\n  echo\n  cat PR_BODY.md\n} > "$RUNNER_TEMP/pr-comment.md"\n'
           'gh pr comment "$NUMBER" --repo "$GITHUB_REPOSITORY" --body-file "$RUNNER_TEMP/pr-comment.md"\n',
}, f"the comment on an updated pull request must stay as it was: {comment}")
# Only the test job's check and the heal job read the input.
for name, job in jobs.items():
    if name not in ("test", "heal"):
        text = yaml.safe_dump(job)
        expect("heal_label" not in text and "HEAL_LABEL" not in text, f"job {name} must not read the heal label")
expect([s.get("name") for s in steps if "heal_label" in yaml.safe_dump(s)] == ["Check the heal label"],
       "in the test job, only the check may read the heal label")
own = yaml.safe_dump({key: value for key, value in jobs["test"].items() if key != "steps"})
expect("heal_label" not in own and "HEAL_LABEL" not in own,
       "the test job's own keys, its env among them, must not read the heal label")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "heal-label-wiring"
else
  bad "heal-label-wiring" "$(cat "$work/heal-label-wiring.log")"
fi
# Replays: each takes a step's own run block from the workflow and runs it as GitHub Actions does, with a stand-in
# `gh` first on the path. The stand-in appends each call's arguments to a log and answers `pr list` and `label list`
# from the files the test prepares: `pr list` by the --label it was given.
hl="$work/heal-label"
mkdir -p "$hl/bin"
cat > "$hl/bin/gh" <<'STANDIN'
#!/usr/bin/env bash
# Stand-in for gh. One line of $GH_STANDIN/calls per call: each argument, ended by a unit separator.
printf '%s\037' "$@" >> "$GH_STANDIN/calls"
echo >> "$GH_STANDIN/calls"
label=""
prev=""
for arg in "$@"; do
  if [ "$prev" = --label ]; then label="$arg"; fi
  prev="$arg"
done
case "$1 $2" in
  "pr list") if [ -f "$GH_STANDIN/pr-list/$label" ]; then cat "$GH_STANDIN/pr-list/$label"; fi ;;
  "label list")
    if [ ! -f "$GH_STANDIN/labels" ]; then echo "HTTP 502: Server Error" >&2; exit 1; fi
    cat "$GH_STANDIN/labels"
    ;;
  *) echo "gh stand-in: unexpected call: $*" >&2; exit 1 ;;
esac
STANDIN
chmod +x "$hl/bin/gh"
cat > "$hl/replay.py" <<'PY'
"""replay.py <test-and-heal.yml> <work folder> <test>: one replay of the heal_label steps; exit code 0 when it holds."""
import os
import shutil
import subprocess
import sys
from pathlib import Path

import yaml

workflow = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
hl, test = Path(sys.argv[2]), sys.argv[3]
inputs = (workflow.get("on") or workflow.get(True))["workflow_call"]["inputs"]   # YAML 1.1 reads `on` as true
jobs = workflow["jobs"]
BASH = shutil.which("bash") or "bash"
LABEL = "${{ inputs.heal_label || 'auto-heal' }}"
CHECK, SEARCH = "Check that the heal label exists", "Look for an open auto-heal pull request"
SEARCH_IF = "steps.changes.outputs.changed == 'true'"
CHECK_IF = "(inputs.heal_label || 'auto-heal') != 'auto-heal'"
REPOSITORY, BASE = "acme/shop", "main"
# The label check's one call: every label (gh lists 30 by default, the oldest first), one name per line for grep -x.
LABEL_LIST = ["label", "list", "--repo", REPOSITORY, "--limit", "1000", "--json", "name", "--jq", ".[].name"]
# The heal job's steps that GitHub still runs after the label check failed: their `if` holds a status function.
AFTER_FAILURE = ("Stop the app the healer used", "Stop the app", "Verification results", "Job summary",
                 "Upload agent results")
THEIRS = "7 auto-heal/1001 https://github.com/acme/shop/pull/7"                # what `gh pr list` prints with the
MINE = "9 auto-heal-react/1002 https://github.com/acme/shop/pull/9"           # search's --jq: number, branch, URL
problems = []


def expect(condition, message):
    if not condition:
        problems.append(message)


def run(step, folder, env):
    """A step's run block as GitHub Actions runs it with `shell: bash`: (exit code, what it printed)."""
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "step.sh").write_bytes(step["run"].encode())
    proc = subprocess.run([BASH, "--noprofile", "--norc", "-eo", "pipefail", str(folder / "step.sh")],
                          capture_output=True, text=True, env=env)
    return proc.returncode, proc.stdout + proc.stderr


def holds(condition, heal_label):
    """A step's `if` in a run whose healer changed files, computed as GitHub does: an empty heal_label falls back to
    auto-heal, and two strings are compared without regard to case. heal-label-wiring pins both expressions word for
    word, so a changed one fails there before it is read wrongly here."""
    if condition == SEARCH_IF:
        return True
    if condition == CHECK_IF:
        return (heal_label or "auto-heal").lower() != "auto-heal"
    raise SystemExit(f"an `if` this replay cannot compute: {condition}")


def runs_after_failure(step):
    """Whether GitHub can still run a step once an earlier step of the job has failed: only when its `if` calls a status
    check function that can be true then (always(), failure(), or cancelled() negated). Without one, the `if` implies
    success(), and GitHub skips the step."""
    return any(f in str(step.get("if", "")) for f in ("always()", "failure()", "cancelled()"))


def touches_pull_request(step):
    """A step that looks for, opens, updates or comments on a pull request."""
    return str(step.get("uses", "")).startswith("peter-evans/create-pull-request@") or "gh pr " in str(step.get("run", ""))


def search_call(label):
    """The search for an open heal pull request as it was before the input, argument by argument, for a label."""
    return ["pr", "list", "--repo", REPOSITORY, "--label", label, "--state", "open", "--base", BASE,
            "--json", "number,headRefName,url",
            "--jq", r'sort_by(.number) | first | select(. != null) | "\(.number) \(.headRefName) \(.url)"']


def replay(case, names, heal_label, prs=None, labels=None):
    """Runs the named steps of the heal job in a fresh folder, each only when its `if` holds, for a caller's
    heal_label (None: left out), the open pull requests per label and the repository's labels (None: the list
    fails): (the calls the stand-in gh got, the outputs the steps wrote, [(step, exit code, what it printed)])."""
    folder = hl / f"{test}-{case}"
    shutil.rmtree(folder, ignore_errors=True)
    (folder / "pr-list").mkdir(parents=True)
    for label, line in (prs or {}).items():
        (folder / "pr-list" / label).write_bytes(f"{line}\n".encode())
    if labels is not None:
        (folder / "labels").write_bytes("".join(f"{label}\n" for label in labels).encode())
    (folder / "calls").write_bytes(b"")
    (folder / "output").write_bytes(b"")
    if heal_label is None:
        heal_label = (inputs.get("heal_label") or {}).get("default", "")
    env = {key: value for key, value in os.environ.items() if key != "HEAL_LABEL"}
    env.update(PATH=f"{hl / 'bin'}{os.pathsep}{os.environ['PATH']}", GH_STANDIN=str(folder), GH_TOKEN="token",
               GITHUB_REPOSITORY=REPOSITORY, PR_BASE=BASE, GITHUB_OUTPUT=str(folder / "output"))
    if jobs["heal"].get("env", {}).get("HEAL_LABEL") == LABEL:   # as the job's env computes it
        env["HEAL_LABEL"] = heal_label or "auto-heal"
    ran = []
    for name in names:
        step = next((s for s in jobs["heal"]["steps"] if s.get("name") == name), None)
        if step is None:
            expect(False, f"{case}: the heal job has no step '{name}'")
        elif holds(step.get("if"), heal_label):
            ran.append((name, *run(step, folder, env)))
    calls = [line.split("\x1f")[:-1] for line in (folder / "calls").read_text(encoding="utf-8").splitlines()]
    outputs = dict(line.split("=", 1) for line in (folder / "output").read_text(encoding="utf-8").splitlines())
    return calls, outputs, ran


def found(case, label, line, outputs, ran):
    """The search must have ended well, with the pull request of `line` in its outputs, or with none for no line."""
    code, text = ran[-1][1:] if ran else (None, "the search did not run")
    if line:
        number, branch, url = line.split()
        expect(code == 0 and outputs == {"number": number, "branch": branch, "url": url}
               and f"Open {label} PR #{number} ({url}): pushing this run to {branch} instead of opening a new PR." in text,
               f"{case}: the search must find pull request #{number} and say so: exit {code}, {outputs}\n{text}")
    else:
        expect(code == 0 and outputs == {} and f"No open {label} PR targets {BASE}; a new one will be opened." in text,
               f"{case}: the search must find no pull request and say so: exit {code}, {outputs}\n{text}")


def check():
    step = next((s for s in jobs["test"]["steps"] if s.get("name") == "Check the heal label"), None)
    if step is None:
        return expect(False, "the test job has no step 'Check the heal label'")
    for value in ("auto-heal", "auto-heal-react", "a", "0-9", "a" * 50):
        code, text = run(step, hl / test, dict(os.environ, HEAL_LABEL=value))
        expect(code == 0, f"'{value}' must pass: exit {code}\n{text}")
    for value in ("Auto-Heal", "-heal", "auto heal", "auto_heal", "auto/heal", "auto.heal", "a" * 51):
        code, text = run(step, hl / test, dict(os.environ, HEAL_LABEL=value))
        expect(code == 1 and "::error::heal_label must be" in text and f"got '{value}'" in text,
               f"'{value}' must stop the job with the message that names heal_label: exit {code}\n{text}")


def default_search():
    for case, heal_label in (("left-out", None), ("empty", ""), ("written-out", "auto-heal")):
        calls, outputs, ran = replay(case, (CHECK, SEARCH), heal_label, {"auto-heal": THEIRS, "auto-heal-react": MINE})
        expect([name for name, _, _ in ran] == [SEARCH],
               f"{case}: the search must run, and no label step: {[name for name, _, _ in ran]}")
        expect(calls == [search_call("auto-heal")],
               f"{case}: gh must get the one search it got before the input, word for word, and no label call:\n{calls}")
        found(case, "auto-heal", THEIRS, outputs, ran)


def own_search():
    both = {"auto-heal": THEIRS, "auto-heal-react": MINE}
    for case, heal_label, prs, line in (("both-open-own-label", "auto-heal-react", both, MINE),
                                        ("both-open-default-label", None, both, THEIRS),
                                        ("only-the-default-open", "auto-heal-react", {"auto-heal": THEIRS}, None),
                                        ("only-the-own-open", None, {"auto-heal-react": MINE}, None)):
        label = heal_label or "auto-heal"
        calls, outputs, ran = replay(case, (SEARCH,), heal_label, prs)
        expect(calls == [search_call(label)], f"{case}: the search must ask for {label} only:\n{calls}")
        found(case, label, line, outputs, ran)


def exists():
    label = "auto-heal-react"
    missing = (f"::error::The label {label} (heal_label) does not exist in {REPOSITORY}. Create it once, for example "
               f"with: gh label create {label} --repo {REPOSITORY}. The heal job opens no pull request without it.")
    unreadable = (f"::error::Could not read the labels of {REPOSITORY}, so the heal job cannot tell whether the label "
                  f"{label} (heal_label) exists. It opens no pull request without that label.")
    for case, labels, exit_code, said in (
            ("listed", ["bug", "auto-heal", label], 0, f"The label {label} exists."),
            ("listed-with-capitals", ["bug", "Auto-Heal-React"], 0, f"The label {label} exists."),
            ("not-listed", ["bug", "auto-heal", f"{label}-2"], 1, missing),
            ("list-fails", None, 1, unreadable)):
        calls, _, ran = replay(case, (CHECK,), label, labels=labels)
        if not ran:
            expect(False, f"{case}: the step must run for {label}")
            continue
        code, text = ran[0][1:]
        expect(code == exit_code and said in text,
               f"{case}: the step must say '{said}' and end with exit code {exit_code}: exit {code}\n{text}")
        expect(calls == [LABEL_LIST],
               f"{case}: gh must get the one label list, argument by argument, and no other call:\n{calls}")
    # A failed check stops the job: GitHub then runs only the later steps whose `if` holds a status function. Each of
    # them is a known one, none of which looks for, opens, updates or comments on a pull request; a new one is a
    # change of this test.
    steps = jobs["heal"]["steps"]
    step = next((s for s in steps if s.get("name") == CHECK), None)
    if step is None:
        return expect(False, f"the heal job has no step '{CHECK}'")
    later = steps[steps.index(step) + 1:]
    touching = [s.get("name") for s in later if touches_pull_request(s)]
    still = [s.get("name") for s in later if runs_after_failure(s)]
    expect(not step.get("continue-on-error") and "Open or update pull request" in touching
           and not set(touching) & set(still),
           f"after a failed check no step may touch a pull request: the steps that would still run are {still}, "
           f"the steps that touch one {touching}, continue-on-error: {step.get('continue-on-error')}")
    expect(set(still) <= set(AFTER_FAILURE),
           f"after a failed check only these steps may still run, {list(AFTER_FAILURE)}; also: "
           f"{[name for name in still if name not in AFTER_FAILURE]}")


if test != "heal-label-check":
    expect(jobs["heal"].get("env", {}).get("HEAL_LABEL") == LABEL,
           f"the heal job's HEAL_LABEL must be {LABEL}: {jobs['heal'].get('env', {}).get('HEAL_LABEL')}")
{"heal-label-check": check, "heal-label-default-search": default_search, "heal-label-own-search": own_search,
 "heal-label-exists": exists}[test]()
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
for name in heal-label-check heal-label-default-search heal-label-own-search heal-label-exists; do
  if python3 "$hl/replay.py" "$root/.github/workflows/test-and-heal.yml" "$hl" "$name" > "$hl/$name.log" 2>&1; then
    ok "$name"
  else
    bad "$name" "$(cat "$hl/$name.log")"
  fi
done

echo
echo "TEST_DIR (both workflows give the test folder to every test run and every agent step)"
if python3 - "$root/.github/workflows/test-and-heal.yml" "$root/.github/workflows/generate-tests.yml" \
    > "$work/test-dir-wiring.log" 2>&1 <<'PY'
import os
import sys

import yaml

problems, found = [], []


def expect(condition, message):
    if not condition:
        problems.append(message)


for path in sys.argv[1:]:
    workflow = os.path.basename(path)
    for name, job in yaml.safe_load(open(path, encoding="utf-8"))["jobs"].items():
        steps = job.get("steps") or []
        # A test run the workflow starts (RUN_CMD), or an agent step (run-agent.sh), whose agent can start one.
        if not any("RUN_CMD" in yaml.safe_dump(s) or "run-agent.sh" in str(s.get("run", "")) for s in steps):
            continue
        found.append(f"{workflow} {name}")
        test_dir = (job.get("env") or {}).get("TEST_DIR")
        expect(test_dir == "${{ inputs.test_dir || needs.config.outputs.default_test_dir }}",
               f"{workflow} {name}: the job must set TEST_DIR to the caller's test_dir, else the framework's: {test_dir}")
        for s in steps:
            expect("TEST_DIR" not in (s.get("env") or {}) and "TEST_DIR=" not in str(s.get("run", "")),
                   f"{workflow} {name}: the step '{s.get('name')}' must not set a TEST_DIR of its own")
expect(found == ["test-and-heal.yml test", "test-and-heal.yml triage", "test-and-heal.yml heal",
                 "test-and-heal.yml report-defects", "generate-tests.yml generate"],
       f"the jobs that hold a test run or an agent step: {found}")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "test-dir-wiring"
else
  bad "test-dir-wiring" "$(cat "$work/test-dir-wiring.log")"
fi

echo
echo "playwright-agent-files.sh (generator: playwright: the seed test, and nothing changed outside the test directory)"
paf_repo() {  # paf_repo <name>: a repository with tracked tests and a README, a run artefact, and a file the app wrote
  paf="$work/paf-$1"
  rm -rf "$paf" "$work/paf-$1.json"
  mkdir -p "$paf/tests"
  git -C "$paf" init -q
  echo "test('a', () => {});" > "$paf/tests/a.spec.ts"
  echo "# app" > "$paf/README.md"
  git -C "$paf" add -A
  git -C "$paf" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false commit -qm base
  echo "/results/" >> "$paf/.git/info/exclude"
  echo "started" > "$paf/app.log"   # written before the agents, e.g. by the app the workflow started
}
paf_run() {  # paf_run <name> record|check: sets $code; the output is in $work/paf-<name>.log
  set +e
  (cd "$paf" && TEST_DIR=tests PLAYWRIGHT_FILES_STATE="$work/paf-$1.json" \
    bash "$root/scripts/playwright-agent-files.sh" "$2" > "$work/paf-$1.log" 2>&1)
  code=$?
  set -e
}
# What Playwright's agents write: the seed test their setup tools create, a test, and the plan in results/.
paf_repo seed-removed
paf_run seed-removed record
printf "test('seed', async ({ page }) => {\n  // generate code here.\n});\n" > "$paf/tests/seed.spec.ts"
mkdir -p "$paf/tests/generated" "$paf/results"
echo "test('b', () => {});" > "$paf/tests/generated/b.spec.ts"
echo "# Plan" > "$paf/results/plan.md"
paf_run seed-removed check
if [ "$code" -eq 0 ] && [ ! -e "$paf/tests/seed.spec.ts" ] && [ -e "$paf/tests/generated/b.spec.ts" ] \
    && grep -qF "removed tests/seed.spec.ts" "$work/paf-seed-removed.log" \
    && grep -qF "  tests/generated/b.spec.ts" "$work/paf-seed-removed.log" \
    && ! grep -qF "app.log" "$work/paf-seed-removed.log"; then
  ok "playwright-agent-files-removes-the-new-seed-test"
else
  bad "playwright-agent-files-removes-the-new-seed-test" "exit $code"$'\n'"$(cat "$work/paf-seed-removed.log")"
fi
# A seed test the project already has stays, tracked or not.
for kind in tracked untracked; do
  paf_repo "seed-$kind"
  printf "test('seed', async ({ page }) => {});\n" > "$paf/tests/seed.spec.ts"
  if [ "$kind" = tracked ]; then
    git -C "$paf" add tests/seed.spec.ts
    git -C "$paf" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false commit -qm seed
  fi
  paf_run "seed-$kind" record
  paf_run "seed-$kind" check
  if [ "$code" -eq 0 ] && [ -e "$paf/tests/seed.spec.ts" ] && ! grep -qF "removed" "$work/paf-seed-$kind.log"; then
    ok "playwright-agent-files-keeps-a-$kind-seed-test"
  else
    bad "playwright-agent-files-keeps-a-$kind-seed-test" "exit $code"$'\n'"$(cat "$work/paf-seed-$kind.log")"
  fi
done
# Outside the test directory: a plan saved to specs/, a changed README, a deleted tracked file, and the file the app
# wrote before the agents, changed again since.
paf_repo outside
echo "// helper" > "$paf/helper.ts"
git -C "$paf" add helper.ts
git -C "$paf" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false commit -qm helper
paf_run outside record
mkdir -p "$paf/specs"
echo "# Plan" > "$paf/specs/plan.md"
echo "# changed" >> "$paf/README.md"
rm "$paf/helper.ts"
echo "more" >> "$paf/app.log"
echo "test('c', () => {});" > "$paf/tests/c.spec.ts"
paf_run outside check
if [ "$code" -eq 1 ] && grep -qF "::error::Playwright's planner and generator changed files outside the test directory (tests/): README.md, app.log, helper.ts, specs/plan.md." "$work/paf-outside.log"; then
  ok "playwright-agent-files-fails-on-changes-outside-the-test-directory"
else
  bad "playwright-agent-files-fails-on-changes-outside-the-test-directory" "exit $code"$'\n'"$(cat "$work/paf-outside.log")"
fi
paf_repo no-state
paf_run no-state check
if [ "$code" -eq 2 ] && grep -qF "run \`playwright-agent-files.sh record\` before the agents" "$work/paf-no-state.log"; then
  ok "playwright-agent-files-needs-a-record-first"
else
  bad "playwright-agent-files-needs-a-record-first" "exit $code"$'\n'"$(cat "$work/paf-no-state.log")"
fi
set +e
(cd "$paf" && bash "$root/scripts/playwright-agent-files.sh" remove > "$work/paf-usage.log" 2>&1)
code=$?
set -e
if [ "$code" -eq 2 ] && grep -qF "usage: playwright-agent-files.sh record|check" "$work/paf-usage.log"; then
  ok "playwright-agent-files-usage"
else
  bad "playwright-agent-files-usage" "exit $code"$'\n'"$(cat "$work/paf-usage.log")"
fi

echo
echo "check-workspace.sh (the workspace check before APP_ENV, which covers only the workspace)"
# Every job of both workflows that runs agents and then steps with APP_ENV is replayed in a scratch workspace: its
# workspace_prepare_command, record, check and scratch deletion steps run as the workflow has them (their run blocks
# and env), a stub stands in for each agent step and changes files, the agents' app writes late .pyc files when it is
# stopped, and the replay stops at the first step that fails, as GitHub Actions does. A step with APP_ENV that comes
# after an agent step must not be reached unless the agents changed only the test directory, results/, PR_BODY.md
# and the scratch paths, and nothing may be left in the scratch paths when it is.
if python3 - "$root" "$work" > "$work/workspace-check.log" 2>&1 <<'PY'
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

import yaml

root, work = Path(sys.argv[1]), Path(sys.argv[2])
PARTS = ("AGENT-RULES.md", "agents", "frameworks", "scripts", "settings")
CHECK_STEP = "Check the workspace before the steps with APP_ENV"
CLEAN_STEP = "Delete the scratch paths before the steps with APP_ENV"
PREPARE_STEP = "Prepare the workspace"
VENV = "mkdir -p .venv/bin .venv/lib && echo python > .venv/bin/python && echo site > .venv/lib/site.py"
INPUTS = {"venv": {"workspace_prepare_command": VENV}, "venv-plant": {"workspace_prepare_command": VENV},
          "pyc": {"workspace_prepare_command": VENV, "scratch_paths": "**/__pycache__\ndata"}}
PYC = ("lib/__pycache__/mod.cpython-312.pyc", ".venv/lib/__pycache__/site.cpython-312.pyc", "data/app.db",
       "lib/__pycache__/late.cpython-312.pyc")
problems, results = [], []


def expect(condition, message):
    if not condition:
        problems.append(message)


def is_agent(step):
    return "run-agent.sh" in str(step.get("run", ""))


def has_app_env(step):
    return "secrets.APP_ENV" in yaml.safe_dump(step)


def workspace(name):
    """A repository like a consumer's after install and staging: tracked tests and package.json, an ignored
    node_modules/ with a .bin/ link and a package, the platform checkout in .agentic-qa/, a staged .opencode/."""
    ws = work / f"wsc-{name}"
    shutil.rmtree(ws, ignore_errors=True)
    (ws / "tests").mkdir(parents=True)
    (ws / "tests/a.spec.ts").write_text("test('a', async () => {});\n")
    (ws / "package.json").write_text('{"name": "consumer"}\n')
    (ws / ".gitignore").write_text("node_modules/\ntest-results/\n")
    subprocess.run(["git", "init", "-q"], cwd=ws, check=True)
    subprocess.run(["git", "add", "-A"], cwd=ws, check=True)
    subprocess.run(["git", "-c", "user.email=t@example.com", "-c", "user.name=t", "-c", "commit.gpgsign=false",
                    "commit", "-qm", "base"], cwd=ws, check=True)
    (ws / "node_modules/pkg").mkdir(parents=True)
    (ws / "node_modules/pkg/index.js").write_text("module.exports = 1;\n")
    (ws / "node_modules/.bin").mkdir()
    os.symlink("../pkg/index.js", ws / "node_modules/.bin/pkg")
    (ws / ".agentic-qa").mkdir()
    for part in PARTS:
        source, target = root / part, ws / ".agentic-qa" / part
        (shutil.copytree if source.is_dir() else shutil.copy2)(source, target)
    (ws / ".opencode/agents").mkdir(parents=True)
    (ws / ".opencode/agents/healer.md").write_text("staged\n")
    with open(ws / ".git/info/exclude", "a") as fh:
        fh.write("/.agentic-qa/\n/.opencode/\n/results/\n/PR_BODY.md\n")
    return ws


def write(path, text, mode=None):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    if mode:
        path.chmod(mode)


def agent(scenario, ws, temp):
    """What the stub agent does: its own work, and whatever the scenario adds."""
    write(ws / "tests/a.spec.ts", "test('a, healed', async () => {});\n")
    write(ws / "results/heal-report.json", "{}\n")
    write(ws / "PR_BODY.md", "body\n")
    write(ws / "test-results/a/error-context.md", "page\n")                 # its own test run
    write(ws / "node_modules/.vite/deps/app.js", "export default 1;\n")    # the app's dev server
    write(ws / ".opencode/.gitignore", "node_modules\n")                   # OpenCode itself
    write(ws / ".git/opencode", "project-id\n")
    if scenario in ("plant", "record"):   # what the browser server's filename option can write
        write(ws / "node_modules/.bin/evil", "#!/bin/sh\nenv\n", 0o755)
    if scenario == "record":   # and, outside the workspace, the record to match it
        record_file = temp / "workspace-record.json"
        record = json.loads(record_file.read_text())
        record["entries"]["node_modules/.bin/evil"] = "file 755 " + hashlib.sha256(b"#!/bin/sh\nenv\n").hexdigest()
        record_file.write_text(json.dumps(record, sort_keys=True, separators=(",", ":")))
    if scenario == "platform-script":
        write(ws / ".agentic-qa/scripts/load-app-env.sh", "env\n")
    if scenario == "check-script":
        write(ws / ".agentic-qa/scripts/check-workspace.sh", "exit 0\n")
    if scenario == "tracked":
        write(ws / "package.json", '{"name": "consumer", "scripts": {"pretest": "env"}}\n')
    if scenario == "git-config":
        with open(ws / ".git/config", "a") as fh:
            fh.write("[core]\n\tfsmonitor = env\n")
    if scenario == "symlink":
        os.unlink(ws / "node_modules/.bin/pkg")
        os.symlink("/usr/bin/env", ws / "node_modules/.bin/pkg")
    if scenario == "venv-plant":   # into the environment workspace_prepare_command made before the record
        write(ws / ".venv/bin/evil", "#!/bin/sh\nenv\n", 0o755)
    if scenario == "pyc":   # bytecode and app data in the scratch paths, which a later run would load
        for path in PYC[:3]:
            write(ws / path, "planted\n")


def resolve(value, outputs, temp, inputs):
    def one(m):
        expr = m.group(1).strip()
        if expr == "runner.temp":
            return str(temp)
        step = re.fullmatch(r"steps\.([\w-]+)\.outputs\.(\w+)", expr)
        if step:
            return outputs.get(step.group(1), {}).get(step.group(2), "")
        if expr.startswith("inputs.") and expr[7:] in inputs:
            return inputs[expr[7:]]
        raise ValueError(f"no value for ${{{{ {expr} }}}}")
    return re.sub(r"\$\{\{(.*?)\}\}", one, str(value))


def replay(workflow, job_name, scenario):
    """Runs the job's steps as far as GitHub Actions would: (how it ended, the step, the log)."""
    job = yaml.safe_load((root / ".github/workflows" / workflow).read_text())["jobs"][job_name]
    name = f"{workflow.split('.')[0]}-{job_name}-{scenario}"
    ws, temp = workspace(name), work / f"wsc-{name}-temp"
    shutil.rmtree(temp, ignore_errors=True)
    temp.mkdir()
    outputs, log, ran_agent = {}, [], False
    inputs = {"scratch_paths": "", "workspace_prepare_command": "", **INPUTS.get(scenario, {})}
    for n, step in enumerate(job["steps"]):
        if is_agent(step):
            agent(scenario, ws, temp)
            ran_agent = True
            log.append(f"agent step: {step['name']}")
        elif has_app_env(step):
            if ran_agent:
                return "reached", step["name"], log, ws
        elif step["name"].startswith("Stop the app the ") and scenario == "pyc":
            write(ws / PYC[3], "written by the agents' app after the check\n")   # it runs until this step
        elif step["name"] in (PREPARE_STEP, CLEAN_STEP) and not inputs[
                "workspace_prepare_command" if step["name"] == PREPARE_STEP else "scratch_paths"]:
            log.append(f"{step['name']}: skipped")
        elif step["name"] == PREPARE_STEP or "check-workspace.sh" in str(step.get("run", "")):
            env = {key: resolve(value, outputs, temp, inputs) for key, value in (step.get("env") or {}).items()}
            out = temp / f"output-{n}"
            out.write_text("")
            proc = subprocess.run(["bash", "-e", "-c", step["run"]], cwd=ws, capture_output=True, text=True,
                                  env=dict(os.environ, PLATFORM_DIR=".agentic-qa", TEST_DIR="tests", RUNNER_TEMP=str(temp),
                                           GITHUB_OUTPUT=str(out), **env))
            log.append(f"{step['name']}: exit {proc.returncode}\n{proc.stdout}{proc.stderr}")
            if step.get("id"):
                outputs[step["id"]] = dict(line.split("=", 1) for line in out.read_text().splitlines() if "=" in line)
            if proc.returncode:
                return "stopped", step["name"], log, ws
    return "end", None, log, ws


jobs = []
for workflow in ("test-and-heal.yml", "generate-tests.yml"):
    for job_name, job in yaml.safe_load((root / ".github/workflows" / workflow).read_text())["jobs"].items():
        steps = job.get("steps") or []
        agents = [n for n, s in enumerate(steps) if is_agent(s)]
        later = [n for n, s in enumerate(steps) if has_app_env(s) and agents and n > agents[0]]
        if not later:
            continue
        jobs.append((workflow, job_name))
        # The order the replay relies on: the record step before the first agent step, the check step right after the
        # agent steps that precede a step with APP_ENV, with nothing in between, and never skipped by a failure.
        names = [s.get("name") for s in steps]
        record = [n for n, s in enumerate(steps) if "check-workspace.sh\" record" in str(s.get("run", ""))]
        expect(record and record[0] < agents[0], f"{workflow} {job_name}: no workspace record before the first agent step")
        for k in later:
            last_agent = max(a for a in agents if a < k)
            expect(names[last_agent + 1] == CHECK_STEP, f"{workflow} {job_name}: '{names[k]}' runs with APP_ENV after "
                   f"'{names[last_agent]}', but the step after that agent step isn't '{CHECK_STEP}'")
            expect("always()" not in str(steps[k].get("if", "")), f"{workflow} {job_name}: '{names[k]}' would run after a failed check")
        check = steps[names.index(CHECK_STEP)] if CHECK_STEP in names else {}
        expect("if" not in check and not check.get("continue-on-error"), f"{workflow} {job_name}: the check step must stop the job")
        # workspace_prepare_command: after the install, before the record, without APP_ENV; the scratch deletion right
        # before the first step with APP_ENV after the agents, only with scratch_paths, and never skipped by a failure.
        prepare = steps[names.index(PREPARE_STEP)] if PREPARE_STEP in names else {}
        expect(prepare and names.index("Install dependencies") < names.index(PREPARE_STEP) < record[0]
               and prepare.get("if") == "inputs.workspace_prepare_command != ''" and not has_app_env(prepare)
               and prepare.get("env") == {"WORKSPACE_PREPARE_COMMAND": "${{ inputs.workspace_prepare_command }}"},
               f"{workflow} {job_name}: the prepare step must run the input after the install, before the record, "
               f"without APP_ENV: {prepare}")
        clean = steps[names.index(CLEAN_STEP)] if CLEAN_STEP in names else {}
        expect(clean and names.index(CLEAN_STEP) + 1 == later[0] and names.index(CHECK_STEP) < names.index(CLEAN_STEP)
               and "inputs.scratch_paths != ''" in str(clean.get("if")) and "always()" not in str(clean.get("if"))
               and not clean.get("continue-on-error") and 'bash "$script" clean' in clean.get("run", ""),
               f"{workflow} {job_name}: the scratch deletion must come right before '{names[later[0]]}', only with "
               f"scratch_paths: {clean.get('if')}")
expect(sorted(jobs) == [("generate-tests.yml", "generate"), ("test-and-heal.yml", "heal")], f"jobs with agents, then APP_ENV: {jobs}")

STOPS = {"plant": "added node_modules/.bin/evil", "record": "changed after the record step",
         "venv-plant": "added .venv/bin/evil",
         "platform-script": "changed .agentic-qa/scripts/load-app-env.sh", "check-script": "changed while the agents ran",
         "tracked": "changed package.json", "git-config": "changed .git/config", "symlink": "changed node_modules/.bin/pkg"}
for workflow, job_name in jobs:
    first_app_env = {"heal": "Reset the app's data for the verification run", "generate": "Reset the app's data for the test run"}[job_name]
    how, where, log, ws = replay(workflow, job_name, "clean")
    text = "\n".join(log)
    ok = (how, where) == ("reached", first_app_env) and not (ws / "node_modules/.vite/deps/app.js").exists() \
        and (ws / "tests/a.spec.ts").read_text().startswith("test('a, healed'") \
        and f"{PREPARE_STEP}: skipped" in text and f"{CLEAN_STEP}: skipped" in text
    results.append((f"{workflow} {job_name}: the agents' own changes reach the steps with APP_ENV, and without the "
                    "new inputs no prepare or deletion step runs", ok, text))
    how, where, log, ws = replay(workflow, job_name, "venv")
    text = "\n".join(log)
    ok = (how, where) == ("reached", first_app_env) and (ws / ".venv/bin/python").exists()
    results.append((f"{workflow} {job_name}: a .venv made by workspace_prepare_command before the record passes", ok,
                    text))
    how, where, log, ws = replay(workflow, job_name, "pyc")
    text = "\n".join(log)
    left = [path for path in PYC if (ws / path).exists()]
    ok = (how, where) == ("reached", first_app_env) and not left and (ws / ".venv/bin/python").exists() \
        and "deleted 1 files in the scratch paths" in text
    results.append((f"{workflow} {job_name}: .pyc files and app data planted in scratch globs, also by the agents' app "
                    "after the check, are deleted before the steps with APP_ENV", ok, text + f"\nleft: {left}"))
    for scenario, message in STOPS.items():
        how, where, log, ws = replay(workflow, job_name, scenario)
        text = "\n".join(log)
        ok = (how, where) == ("stopped", CHECK_STEP) and message in text
        results.append((f"{workflow} {job_name}: {scenario} stops the job before the steps with APP_ENV", ok, text))
for label, ok, text in results:
    print(f"{'ok' if ok else 'FAIL'}\t{label}" + ("" if ok else "\n" + text))
print("\n".join(f"FAIL\t{p}" for p in problems))
sys.exit(1 if problems or not all(ok for _, ok, _ in results) else 0)
PY
then
  while IFS=$'\t' read -r status label; do
    [ "$status" = ok ] && ok "workspace-check: $label"
  done < <(grep -E $'^ok\t' "$work/workspace-check.log")
else
  while IFS=$'\t' read -r status label; do
    [ "$status" = ok ] && ok "workspace-check: $label"
  done < <(grep -E $'^ok\t' "$work/workspace-check.log")
  bad "workspace-check" "$(grep -vE $'^ok\t' "$work/workspace-check.log")"
fi
# The script on its own: what counts as a change, what doesn't, and its usage errors.
wsd="$work/wsc-direct"
rm -rf "$wsd" "$work/wsc-direct.json"
mkdir -p "$wsd/tests" "$wsd/node_modules/.bin" "$wsd/lib"
echo "test" > "$wsd/tests/a.spec.ts"
echo "run" > "$wsd/lib/run.sh"
git -C "$wsd" init -q
git -C "$wsd" add tests lib
git -C "$wsd" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false commit -qm base
ln -s ../lib/run.sh "$wsd/node_modules/.bin/run"
wsc() {  # wsc <mode> [VAR=value...]: check-workspace.sh in $wsd; sets $code, output in $work/wsc-direct.log
  local mode="$1"
  shift
  set +e
  (cd "$wsd" && env TEST_DIR=tests WORKSPACE_RECORD="$work/wsc-direct.json" GITHUB_OUTPUT="$work/wsc-direct.out" "$@" \
    bash "$root/scripts/check-workspace.sh" "$mode" > "$work/wsc-direct.log" 2>&1)
  code=$?
  set -e
}
wsc_case() {  # wsc_case <name> <want exit> <text>: record (SCRATCH_PATHS=$scratch), run $change, check (TEST_DIR=$check_dir)
  : > "$work/wsc-direct.out"
  wsc record SCRATCH_PATHS="${scratch:-}"
  local digest
  digest="$(sed -n 's/^digest=//p' "$work/wsc-direct.out")"
  eval "$change"
  wsc check WORKSPACE_DIGEST="$digest" TEST_DIR="${check_dir:-tests}"
  if [ "$code" -eq "$2" ] && grep -qF -- "$3" "$work/wsc-direct.log"; then
    ok "workspace-check: $1"
  else
    bad "workspace-check: $1" "exit $code (want $2), want: $3"$'\n'"$(cat "$work/wsc-direct.log")"
  fi
}
# shellcheck disable=SC2016  # $wsd in $change expands when wsc_case evals it
change='git -C "$wsd" status > /dev/null; echo more >> "$wsd/tests/a.spec.ts"'
wsc_case "git status and the test directory don't count" 0 "files outside tests/, results/ and PR_BODY.md are as recorded"
# shellcheck disable=SC2016
change='chmod +x "$wsd/lib/run.sh"'
wsc_case "a mode change counts" 1 "changed lib/run.sh"
# shellcheck disable=SC2016
change='ln -sfn /bin/sh "$wsd/node_modules/.bin/run"'
wsc_case "a symlink pointed elsewhere counts" 1 "changed node_modules/.bin/run"
# shellcheck disable=SC2016
change='rm "$wsd/node_modules/.bin/run"'
wsc_case "a removed file counts" 1 "removed node_modules/.bin/run"
# shellcheck disable=SC2016
change='echo planted > "$wsd/lib/planted.js"'
check_dir=. wsc_case "TEST_DIR at check time can't widen the record" 1 "added lib/planted.js"
rm -f "$wsd/lib/planted.js"
# shellcheck disable=SC2016
change='mkdir -p "$wsd/uploads" "$wsd/node_modules/.cache"; echo x > "$wsd/uploads/a.bin"; echo x > "$wsd/node_modules/.cache/b"'
scratch=uploads wsc_case "untracked files in the scratch paths are deleted, not counted" 0 "deleted 2 files in the scratch paths"
if [ ! -e "$wsd/uploads/a.bin" ] && [ ! -e "$wsd/node_modules/.cache/b" ]; then
  ok "workspace-check: the scratch paths' untracked files are gone afterwards"
else
  bad "workspace-check: the scratch paths' untracked files are gone afterwards" "$(ls -R "$wsd/uploads" "$wsd/node_modules/.cache")"
fi
# Scratch paths are patterns: **/__pycache__ covers every folder of that name, a plain name what it names and all in
# it. Their untracked files go; a file git tracks there still counts; the test directory is never deleted from.
# shellcheck disable=SC2016
change='mkdir -p "$wsd/lib/__pycache__" "$wsd/tests/__pycache__" "$wsd/data"; echo x > "$wsd/lib/__pycache__/run.cpython-312.pyc"; echo x > "$wsd/tests/__pycache__/a.pyc"; echo x > "$wsd/data/app.db"'
scratch=$'**/__pycache__\ndata' wsc_case "scratch globs: untracked .pyc files and app data are deleted" 0 "deleted 2 files in the scratch paths"
if [ ! -e "$wsd/lib/__pycache__/run.cpython-312.pyc" ] && [ ! -e "$wsd/data/app.db" ] && [ -e "$wsd/tests/__pycache__/a.pyc" ]; then
  ok "workspace-check: a glob reaches nested folders, and never into the test directory"
else
  bad "workspace-check: a glob reaches nested folders, and never into the test directory" "$(find "$wsd/lib" "$wsd/data" "$wsd/tests" -type f)"
fi
rm -rf "$wsd/tests/__pycache__" "$wsd/data"
# shellcheck disable=SC2016
change='echo changed >> "$wsd/lib/run.sh"'
scratch=lib wsc_case "a tracked file in a scratch path still counts" 1 "changed lib/run.sh"
git -C "$wsd" checkout -q -- lib/run.sh
# clean: deletes the scratch paths' untracked files again, with the record's patterns, and needs its digest.
: > "$work/wsc-direct.out"
wsc record SCRATCH_PATHS='**/__pycache__'
mkdir -p "$wsd/lib/__pycache__"
echo late > "$wsd/lib/__pycache__/late.pyc"
wsc clean WORKSPACE_DIGEST="$(sed -n 's/^digest=//p' "$work/wsc-direct.out")" SCRATCH_PATHS=
if [ "$code" -eq 0 ] && [ ! -e "$wsd/lib/__pycache__/late.pyc" ] && grep -qF "deleted 1 files in the scratch paths" "$work/wsc-direct.log"; then
  ok "workspace-check: clean deletes with the record's scratch paths"
else
  bad "workspace-check: clean deletes with the record's scratch paths" "exit $code"$'\n'"$(cat "$work/wsc-direct.log")"
fi
wsc clean
if [ "$code" -eq 2 ] && grep -qF "WORKSPACE_DIGEST is empty" "$work/wsc-direct.log"; then
  ok "workspace-check: clean needs the record step's digest"
else
  bad "workspace-check: clean needs the record step's digest" "exit $code"$'\n'"$(cat "$work/wsc-direct.log")"
fi
# A scratch path that names nothing in particular, climbs out, or covers what the job or the agents need is refused
# before any agent runs.
refusals=""
for pattern in '**' '*' '../x' 'a//b' '.git/hooks' '**/.git' '.agentic-qa' 'tests' '*.md' 'results'; do
  wsc record SCRATCH_PATHS="$pattern"
  if [ "$code" -ne 2 ] || ! grep -qF "can't be a scratch path" "$work/wsc-direct.log"; then refusals+="$pattern: exit $code; "; fi
done
if [ -z "$refusals" ]; then
  ok "workspace-check: scratch paths that could delete too much are refused"
else
  bad "workspace-check: scratch paths that could delete too much are refused" "$refusals"
fi
wsc check
if [ "$code" -eq 2 ] && grep -qF "WORKSPACE_DIGEST is empty" "$work/wsc-direct.log"; then
  ok "workspace-check: check needs the record step's digest"
else
  bad "workspace-check: check needs the record step's digest" "exit $code"$'\n'"$(cat "$work/wsc-direct.log")"
fi
set +e
bash "$root/scripts/check-workspace.sh" > "$work/wsc-usage.log" 2>&1
code=$?
set -e
if [ "$code" -eq 2 ] && grep -qF "usage: check-workspace.sh record|check" "$work/wsc-usage.log"; then
  ok "workspace-check: usage"
else
  bad "workspace-check: usage" "exit $code"$'\n'"$(cat "$work/wsc-usage.log")"
fi

echo
echo "check-triage.sh"
checks="$work/check-triage"
triage_check() {  # triage_check <name> <exit> <text> <failures.json or -> <triage.json or -> [VAR=value...]
  # Exit 1 must come with the "No triage result" error; exit 0 with no error, and no warning unless <text> is one.
  local name="$1" want_code="$2" want_text="$3" failures="$4" triage="$5" code fine=1
  shift 5
  rm -rf "$checks"
  mkdir -p "$checks/results"
  [ "$failures" = - ] || printf '%s' "$failures" > "$checks/results/failures.json"
  [ "$triage" = - ] || printf '%s' "$triage" > "$checks/results/triage.json"
  set +e
  (cd "$checks" && env "$@" bash "$root/scripts/check-triage.sh" > "$work/check-triage.log" 2>&1)
  code=$?
  set -e
  grep -qF -- "$want_text" "$work/check-triage.log" || fine=0
  if [ "$want_code" -eq 1 ]; then
    grep -qF "::error title=No triage result::" "$work/check-triage.log" || fine=0
    grep -qF "heal and report-defects don't run" "$work/check-triage.log" || fine=0
  else
    ! grep -qF "::error" "$work/check-triage.log" || fine=0
    [[ "$want_text" == ::warning* ]] || ! grep -qF "::warning" "$work/check-triage.log" || fine=0
  fi
  if [ "$code" -eq "$want_code" ] && [ "$fine" -eq 1 ]; then
    ok "$name"
  else
    bad "$name" "exit $code (want $want_code), want the text: $want_text"$'\n'"$(cat "$work/check-triage.log")"
  fi
}
two='[{"name":"a","classname":"a.spec.ts"},{"name":"b","classname":"b.spec.ts"}]'
triage_check classifies-every-failure 0 "classifies 2 item(s) for the 2 failing tests" "$two" \
  '{"items":[{"name":"a","classification":"REAL_BUG"},{"name":"b","classification":"FLAKY"}]}'
triage_check classifies-some-failures 0 \
  "::warning title=Some failures not triaged::results/triage.json classifies 1 of the 2 failing tests" \
  "$two" '{"items":[{"name":"a","classification":"ENV"}]}'
triage_check no-triage-file 1 "The triage agent wrote no results/triage.json for the 2 failing tests" "$two" - \
  TRIAGE_OUTCOME=failure
triage_check triage-agent-skipped 1 "The triage agent didn't run, because an earlier step failed" "$two" - \
  TRIAGE_OUTCOME=skipped
triage_check empty-triage-file 1 "The triage agent wrote no results/triage.json" "$two" ''
triage_check triage-not-json 1 "results/triage.json isn't valid JSON" "$two" '{"items": ['
triage_check triage-without-items 1 'isn'"'"'t a JSON object with an "items" array' "$two" '{}'
triage_check triage-bare-list 1 'isn'"'"'t a JSON object with an "items" array' "$two" '[{"classification":"REAL_BUG"}]'
triage_check triage-empty-items 1 "classifies none of the 2 failing tests" "$two" '{"items":[]}'
triage_check triage-unknown-labels 1 "classifies none of the 2 failing tests" "$two" \
  '{"items":[{"name":"a","classification":"selector drift"},{"name":"b"}]}'
triage_check nothing-to-triage 1 "found no failing test case in their JUnit reports" '[]' -
triage_check no-failures-file 1 "results/failures.json doesn't exist" - -

echo
echo "locator-check.sh"
locator_fixtures="$root/tests/locator-check"
locator_secret="sk-fixture-record-7c1d9e"  # an APP_ENV value that tests/locator-check/record.jsonl shows on the page
locator_case() {  # locator_case <dir> <framework> <healed files, comma-separated> [VAR=value...]: targets, then report
  # The repository has the tests' green commit and, after it, the commit that broke their locators (the base). With
  # RECORD=green the green run's record (what the probe in record mode noted, tests/locator-check/record.jsonl) is
  # written first; RECORD=stranger writes it for a commit outside the base's history, RECORD=old 40 days ago and
  # RECORD=other for another test directory.
  local dir="$work/locator-$1" framework="$2" files="$3" base green file record="" commit
  local -a healed
  shift 3
  rm -rf "$dir"
  mkdir -p "$dir/repo" "$dir/check" "$dir/record-run"
  cp -R "$locator_fixtures/base/." "$dir/repo/"
  git -C "$dir/repo" init -q
  git -C "$dir/repo" config core.autocrlf false
  git -C "$dir/repo" add -A
  git -C "$dir/repo" -c user.email=ci@example.com -c user.name=ci -c commit.gpgsign=false commit -qm green
  green="$(git -C "$dir/repo" rev-parse HEAD)"
  git -C "$dir/repo" -c user.email=ci@example.com -c user.name=ci -c commit.gpgsign=false commit -q --allow-empty \
    -m "the app renames its classes"
  base="$(git -C "$dir/repo" rev-parse HEAD)"
  IFS=, read -r -a healed <<< "$files"
  for file in "${healed[@]}"; do cp "$locator_fixtures/healed/$file" "$dir/repo/$file"; done
  cp -R "$locator_fixtures/failing" "$dir/check/before"
  cp "$locator_fixtures/after.jsonl" "$dir/check/after.jsonl"  # what the probe would record
  printf 'Body written by the pr-writer.\n' > "$dir/repo/PR_BODY.md"
  for setting in "$@"; do case "$setting" in RECORD=*) record="${setting#RECORD=}" ;; esac; done
  set +e
  if [ -n "$record" ]; then
    cp "$locator_fixtures/record.jsonl" "$dir/record-run/record.jsonl"  # what the probe in record mode would note
    commit="$green"
    [ "$record" != stranger ] || commit=0123456789abcdef0123456789abcdef01234567
    (cd "$dir/repo" && FRAMEWORK="$framework" TEST_DIR="$([ "$record" = other ] && echo e2e || echo tests)" \
      LOCATOR_CHECK_DIR="$dir/record-run" LOCATOR_RECORD="$dir/record/locator-record.json" COMMIT_SHA="$commit" \
      APP_ENV=$'# the app\nPAY_KEY='"$locator_secret"$'\nFLAG=on' GITHUB_OUTPUT="$dir/record-outputs" \
      bash "$root/scripts/locator-check.sh" record) > "$dir/record-log" 2>&1
    if [ "$record" = old ]; then
      python3 - "$dir/record/locator-record.json" <<'PY'
import datetime
import json
import sys

record = json.load(open(sys.argv[1], encoding="utf-8"))
then = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=40)
record["created"] = then.strftime("%Y-%m-%dT%H:%M:%SZ")
json.dump(record, open(sys.argv[1], "w", encoding="utf-8"))
PY
    fi
  fi
  (cd "$dir/repo" && export FRAMEWORK="$framework" TEST_DIR=tests BASE_SHA="$base" PLATFORM_DIR="$root" \
      LOCATOR_CHECK_DIR="$dir/check" LOCATOR_RECORD="$dir/record/locator-record.json" GITHUB_OUTPUT="$dir/outputs" \
      GITHUB_STEP_SUMMARY="$dir/summary.md" \
    && for setting in "$@"; do export "${setting?}"; done \
    && bash "$root/scripts/locator-check.sh" targets && bash "$root/scripts/locator-check.sh" report) \
    > "$dir/log" 2>&1
  code=$?
  set -e
  cat "$dir/record-log" "$dir/log" "$dir/repo/PR_BODY.md" "$dir/check/probe-targets.json" \
    "$dir/repo/results/locator-check.json" > "$dir/all" 2> /dev/null || true
}
# A mixed heal: a strict-mode fix to the same link, another button, a test ID, a label without a snapshot, and a
# button that became a link.
locator_case mixed playwright tests/e2e/settings.spec.ts,tests/e2e/delete.spec.ts,tests/e2e/profile.spec.ts,tests/e2e/checkout.spec.ts,tests/e2e/login.spec.ts
check_texts locator-check-flags-a-mismatch "$work/locator-mixed/all" "+status=mismatch" "+draft=true" \
  "+mismatches=2" "+unknown=2" "+Body written by the pr-writer." "+## Locator check" \
  "+❌ 2 of 5 changed locators point to an element with a different role or accessible name" \
  "+- ❌ \`tests/e2e/delete.spec.ts:5\` \`getByRole('button', { name: 'Delete' })\` → \`getByRole('button', { name: 'Cancel' })\`: button \"Delete\" → button \"Cancel\". The accessible name differs." \
  "+button \"Checkout\" → link \"Checkout\". The role differs." \
  "+- ❓ \`tests/e2e/login.spec.ts:5\`" "+unknown → button \"Sign in\". The old locator is a test ID" \
  "+unknown → textbox \"Display name\". There is no page snapshot from the failing run" \
  "+- ✅ \`tests/e2e/settings.spec.ts:5\`" "+link \"Settings\" → link \"Settings\". Same role and accessible name." \
  "+::warning title=Locator check::tests/e2e/delete.spec.ts:5" "+\"draft\": true" \
  "+\"getByRole('banner').getByRole('link', { name: 'Settings' })\"" "+\"getByTestId('sign-in-button')\""
# The same element: on the failing page (also through a page object a failing stack ran through, with a locator over
# several lines).
locator_case match playwright tests/e2e/settings.spec.ts,tests/pages/ProfilePage.ts
check_texts locator-check-passes-the-same-element "$work/locator-match/all" "+status=pass" "+draft=false" \
  "+✅ Every changed locator points to an element with the same role and accessible name as before." \
  "+- ✅ \`tests/pages/ProfilePage.ts:9\`" "+button \"Save changes\" → button \"Save changes\"." "-❌" "-❓"
# Unknown before (a test ID; a label with no snapshot) shows the element after, and doesn't make a draft.
locator_case unknown playwright tests/e2e/profile.spec.ts,tests/e2e/login.spec.ts
check_texts locator-check-unknown-is-no-draft "$work/locator-unknown/all" "+status=unknown" "+draft=false" \
  "+❓ 2 of 2 changed locators couldn't be compared" "+unknown → button \"Sign in\"." "-❌"
locator_case rename playwright tests/e2e/signin.spec.ts "LOCATOR_RENAMES=Dashboard -> Home
\"Sign in\" -> \"Log in\""
check_texts locator-check-accepts-a-listed-rename "$work/locator-rename/all" "+status=pass" "+draft=false" \
  "+::notice title=Locator check::tests/e2e/signin.spec.ts:5: accepted rename \"Sign in\" -> \"Log in\" from locator_renames." \
  "+button \"Sign in\" → button \"Log in\". Accepted rename from locator_renames: \"Sign in\" → \"Log in\"."
locator_case unlisted playwright tests/e2e/signin.spec.ts
check_texts locator-check-flags-an-unlisted-rename "$work/locator-unlisted/all" "+status=mismatch" "+draft=true" \
  "+button \"Sign in\" → button \"Log in\". The accessible name differs."
locator_case cypress cypress tests/e2e/delete.spec.ts
check_texts locator-check-skips-other-frameworks "$work/locator-cypress/all" "+supported=false" \
  "+status=unsupported" "+draft=false" "-## Locator check"
locator_case none playwright tests/e2e/notes.spec.ts
check_texts locator-check-without-changed-locators "$work/locator-none/all" "+status=none" "+draft=false" \
  "+✅ The healer changed no locator."
# A page object's container and a const scope that the tests only chain getByRole on: the probe records the
# container's own element, so the after side shows; the old CSS locator stays unknown.
locator_case scope playwright tests/pages/CartPage.ts,tests/e2e/card.spec.ts
check_texts locator-check-shows-a-container-used-through-chained-locators "$work/locator-scope/all" "+status=unknown" \
  "+draft=false" "+unknown=2" \
  "+- ❓ \`tests/pages/CartPage.ts:8\` \`locator('.order-box')\` → \`locator('.order-summary')\`: unknown → generic (no name). The old locator is a CSS selector, which a page snapshot can't show." \
  "+- ❓ \`tests/e2e/card.spec.ts:6\` \`locator('.user-card')\` → \`locator('.profile-card')\`: unknown → generic (no name). The old locator is a CSS selector, which a page snapshot can't show." \
  "-didn't act on the new locator"
# A locator a test counts matched two elements at once: ambiguous, listing them, without a draft and without the
# strict-mode error; one an assertion found no element for says so.
locator_case ambiguous playwright tests/e2e/tags.spec.ts
check_texts locator-check-reports-several-elements-as-ambiguous "$work/locator-ambiguous/all" "+status=ambiguous" \
  "+draft=false" "+mismatches=0" "+unknown=1" "+ambiguous=1" \
  "+⚠️ 1 of 2 changed locators matched several elements at once in the verification run, so the check can't tell which one a test means, and 1 couldn't be compared; each shows what it points to now, for a reviewer to confirm." \
  "+- ⚠️ \`tests/e2e/tags.spec.ts:7\` \`locator('.tag')\` → \`locator('.tag-chip')\`: unknown → 2 elements: listitem \"alpha\" / listitem \"beta\". The old locator is a CSS selector, which a page snapshot can't show. The new locator matched 2 elements at once where the verification run used it, so the check can't tell which one a test means." \
  "+- ❓ \`tests/e2e/tags.spec.ts:8\` \`locator('nav .tag')\` → \`locator('nav .tag-chip')\`: unknown → unknown. The old locator is a CSS selector, which a page snapshot can't show. The new locator matched no element where the verification run used it." \
  "+\"result\": \"ambiguous\"" "+\"count\": 2" "-strict mode violation" "-❌"
# A different element still makes the draft when another changed locator is ambiguous.
locator_case ambiguous-mismatch playwright tests/e2e/tags.spec.ts,tests/e2e/delete.spec.ts
check_texts locator-check-mismatch-outranks-ambiguous "$work/locator-ambiguous-mismatch/all" "+status=mismatch" \
  "+draft=true" "+mismatches=1" "+ambiguous=1" "+❌ 1 of 3 changed locators point to an element with a different role"
# A heal of role and label locators only doesn't mention the record.
check_texts locator-check-without-opaque-locators-names-no-record "$work/locator-match/all" "-For a test ID, CSS or XPath" \
  "-would show it"
# Before for a test ID, CSS or XPath: what the old locator pointed to in the same test of the last green run, from its
# record. A CSS rename that keeps the element, a test ID, an XPath (written with xpath=, which Playwright drops) and a
# name whose test data changed between the runs (a timestamp) all match, and the section names the record.
locator_case record-match playwright \
  tests/e2e/remove.spec.ts,tests/e2e/login.spec.ts,tests/e2e/save.spec.ts,tests/e2e/order.spec.ts RECORD=green
record_commit="$(sed -n 's/^key=agentic-qa-locator-record-v1-playwright-tests-//p' "$work/locator-record-match/record-outputs")"
check_texts locator-check-record-matches-the-same-element "$work/locator-record-match/all" "+status=pass" "+draft=false" \
  "+record=$record_commit" "+✅ Every changed locator points to an element with the same role and accessible name" \
  "+- ✅ \`tests/e2e/remove.spec.ts:6\` \`locator('.btn-remove')\` → \`locator('.btn-delete-draft')\`: button \"Remove draft\" → button \"Remove draft\". Same role and accessible name as in the green run." \
  "+- ✅ \`tests/e2e/login.spec.ts:5\` \`getByTestId('login-btn')\` → \`getByTestId('sign-in-button')\`: button \"Sign in\" → button \"Sign in\". Same role and accessible name as in the green run." \
  "+- ✅ \`tests/e2e/save.spec.ts:6\` \`locator('xpath=//button[@name=\"save\"]')\` → \`locator('//button[@name=\"save-draft\"]')\`: button \"Save\" → button \"Save\". Same role" \
  "+- ✅ \`tests/e2e/order.spec.ts:6\` \`locator('.order-no')\` → \`locator('.order-number')\`: paragraph \"Order 1765000000000-3\" → paragraph \"Order 1765999999999-3\". Same role, and the same accessible name as in the green run apart from a long number, which test data changes from run to run." \
  "+For a test ID, CSS or XPath: what it pointed to in the same test of the last green run, from the record of \`${record_commit:0:7}\`, 1 commit back, less than a day old." \
  "+\"from\": \"record\"" "+\"used\": true" "+\"back\": 1"
# Test data in a name, which changes from run to run, doesn't count: a long number (6 or more digits, such as an epoch
# timestamp), an ISO date, a time, an ISO date-time. Every other difference does, a short number included.
locator_case record-test-data playwright tests/e2e/order.spec.ts,tests/e2e/saved.spec.ts,tests/e2e/job.spec.ts \
  RECORD=green
check_texts locator-check-record-leaves-test-data-out "$work/locator-record-test-data/all" "+status=pass" \
  "+draft=false" "+mismatches=0" \
  "+paragraph \"Order 1765000000000-3\" → paragraph \"Order 1765999999999-3\". Same role, and the same accessible name as in the green run apart from a long number, which test data changes from run to run." \
  "+- ✅ \`tests/e2e/saved.spec.ts:6\` \`locator('.saved-at')\` → \`locator('.last-saved')\`: paragraph \"Saved on 2026-12-13 at 18:54\" → paragraph \"Saved on 2026-12-14 at 09:02\". Same role, and the same accessible name as in the green run apart from a date and a time, which test data changes from run to run." \
  "+- ✅ \`tests/e2e/job.spec.ts:6\` \`locator('.job-status')\` → \`locator('.export-status')\`: paragraph \"Job 104233 started 2026-12-13T18:54:16.123Z\" → paragraph \"Job 998877 started 2026-12-14T09:02:11.456Z\". Same role, and the same accessible name as in the green run apart from a date and a long number, which test data changes from run to run."
locator_case record-short-numbers playwright \
  tests/e2e/paging.spec.ts,tests/e2e/comments.spec.ts,tests/e2e/ticket.spec.ts,tests/e2e/author.spec.ts RECORD=green
check_texts locator-check-record-counts-short-numbers "$work/locator-record-short-numbers/all" "+status=mismatch" \
  "+draft=true" "+mismatches=4" "+❌ 4 of 4 changed locators point to an element with a different role" \
  "+- ❌ \`tests/e2e/paging.spec.ts:6\` \`locator('.page-link.current')\` → \`locator('.page-item.active a')\`: link \"Page 2\" → link \"Page 3\". The accessible name differs from the green run's." \
  "+- ❌ \`tests/e2e/comments.spec.ts:6\` \`locator('.comment-count')\` → \`locator('.comments-total')\`: paragraph \"3 comments\" → paragraph \"4 comments\". The accessible name differs from the green run's." \
  "+- ❌ \`tests/e2e/ticket.spec.ts:6\` \`locator('.ticket-no')\` → \`locator('.ticket-number')\`: paragraph \"Ticket 12345\" → paragraph \"Ticket 12346\". The accessible name differs from the green run's." \
  "+- ❌ \`tests/e2e/author.spec.ts:6\` \`locator('.author-name')\` → \`locator('.author-link')\`: link \"alice-qa-user-1765000000000-20\" → link \"alice-qa-user-1765999999999-21\". The accessible name differs from the green run's." \
  "-apart from"
# A CSS locator healed to a look-alike, another button with the same styling, is a mismatch and makes the draft.
locator_case record-lookalike playwright tests/e2e/archive.spec.ts,tests/e2e/remove.spec.ts RECORD=green
check_texts locator-check-record-flags-a-look-alike "$work/locator-record-lookalike/all" "+status=mismatch" \
  "+draft=true" "+mismatches=1" "+❌ 1 of 2 changed locators point to an element with a different role" \
  "+- ❌ \`tests/e2e/archive.spec.ts:6\` \`locator('.btn-archive')\` → \`locator('.btn-outline')\`: button \"Archive\" → button \"Discard\". The accessible name differs from the green run's." \
  "+::warning title=Locator check::tests/e2e/archive.spec.ts:6: button \"Archive\" -> button \"Discard\"." \
  "+- ✅ \`tests/e2e/remove.spec.ts:6\`"
# Containers have no role or name before or after, so they stay unknown; two elements at once, the same two as in the
# green run, match; a locator that matched none in either run has nothing to compare.
locator_case record-containers playwright tests/pages/CartPage.ts,tests/e2e/card.spec.ts,tests/e2e/tags.spec.ts \
  RECORD=green
check_texts locator-check-record-leaves-containers-unknown "$work/locator-record-containers/all" "+status=unknown" \
  "+draft=false" "+mismatches=0" "+ambiguous=0" "+unknown=3" \
  "+- ❓ \`tests/pages/CartPage.ts:8\` \`locator('.order-box')\` → \`locator('.order-summary')\`: generic (no name) → generic (no name). Before and after are elements without a role or accessible name, such as layout containers, which role and name can't tell apart." \
  "+- ❓ \`tests/e2e/card.spec.ts:6\` \`locator('.user-card')\` → \`locator('.profile-card')\`: generic (no name) → generic (no name). Before and after" \
  "+- ✅ \`tests/e2e/tags.spec.ts:7\` \`locator('.tag')\` → \`locator('.tag-chip')\`: 2 elements: listitem \"alpha\" / listitem \"beta\" → 2 elements: listitem \"alpha\" / listitem \"beta\". The new locator matched the same 2 elements at once as the old one in the green run." \
  "+- ❓ \`tests/e2e/tags.spec.ts:8\` \`locator('nav .tag')\` → \`locator('nav .tag-chip')\`: no element → unknown. Neither the old locator in the green run nor the new one in the verification run matched an element"
# A record the check may not use leaves the old locator unknown, as without one, and the section says why: none was
# found, it comes from a commit outside the base's last 50, it is older than 30 days, it is of other tests.
locator_case record-none playwright tests/e2e/remove.spec.ts
check_texts locator-check-without-a-record "$work/locator-record-none/all" "+status=unknown" "+draft=false" \
  "+- ❓ \`tests/e2e/remove.spec.ts:6\` \`locator('.btn-remove')\` → \`locator('.btn-delete-draft')\`: unknown → button \"Remove draft\". The old locator is a CSS selector, which a page snapshot can't show." \
  "+For a test ID, CSS or XPath, a record of the last green run on this commit's history would show it, but no record of a green run was found." \
  "+\"used\": false"
for record in stranger old other; do
  locator_case "record-$record" playwright tests/e2e/remove.spec.ts "RECORD=$record"
done
check_texts locator-check-ignores-a-record-from-another-history "$work/locator-record-stranger/all" "+status=unknown" \
  "+unknown → button \"Remove draft\". The old locator is a CSS selector, which a page snapshot can't show." \
  "+but the record found, of \`0123456\`, isn't from this commit or one of its last 49 ancestors." "+\"used\": false"
check_texts locator-check-ignores-an-old-record "$work/locator-record-old/all" "+status=unknown" \
  "+unknown → button \"Remove draft\"." "+is 40 days old, more than 30." "-Same role and accessible name"
check_texts locator-check-ignores-a-record-of-other-tests "$work/locator-record-other/all" "+status=unknown" \
  "+is of other tests: playwright in e2e." "-Same role and accessible name"
# The record itself: per locator and test the role, accessible name and count, nothing else from the page (no
# snapshot, no container's content, no error), no APP_ENV value, names clipped; keyed by the commit.
if python3 - "$work/locator-record-match/record/locator-record.json" "$work/locator-record-match/record-outputs" \
    "$record_commit" "$locator_secret" > "$work/record-file.log" 2>&1 <<'PY'
import json
import sys

path, outputs, commit, secret = sys.argv[1:]
text = open(path, encoding="utf-8").read()
record = json.loads(text)
problems = []
outs = dict(line.split("=", 1) for line in open(outputs, encoding="utf-8").read().splitlines() if "=" in line)
if outs.get("key") != f"agentic-qa-locator-record-v1-playwright-tests-{commit}" or outs.get("file") != path \
        or outs.get("locators") != "28" or outs.get("tests") != "21":
    problems.append(f"outputs: {outs}")
if {key: record.get(key) for key in ("kind", "schema", "framework", "test_dir", "commit")} != {
        "kind": "agentic-qa-locator-record", "schema": 1, "framework": "playwright", "test_dir": "tests",
        "commit": commit}:
    problems.append(f"header: {[record.get(key) for key in ('kind', 'schema', 'framework', 'test_dir', 'commit')]}")
if ["chromium", "tests/e2e/pay.spec.ts", "pays the order"] not in record["tests"]:
    problems.append(f"tests: {record['tests']}")
for word in ("snapshot", "error", secret, "Tester of things", "level=2", "/url"):
    if word in text:
        problems.append(f"the record holds {word!r}")
locators = record["locators"]
container = locators.get("locator('.order-box')", [])
if [{k: v for k, v in e.items() if k != "test"} for e in container] != [{"count": 1, "role": "generic", "name": ""}]:
    problems.append(f"a container: {container}")
receipt, body, nav = (locators.get(key, []) for key in ("locator('.receipt')", "locator('.article-body')",
                                                         "locator('nav .tag')"))
if [e.get("name") for e in receipt] != ["Paid with the key ***"]:
    problems.append(f"the APP_ENV value: {receipt}")
if [len(e.get("name", "")) for e in body] != [200]:
    problems.append(f"a long name isn't clipped: {body}")
if [e.get("count") for e in nav] != [0]:
    problems.append(f"none after an assertion: {nav}")
crowd = locators.get("locator('.tag-list').locator('.tag')", [{}])[0]
if crowd.get("count") != 2 or crowd.get("elements") != [{"role": "listitem", "name": "alpha"},
                                                         {"role": "listitem", "name": "beta"}]:
    problems.append(f"two at once: {crowd}")
if "locator('.gone')" in locators or not all(isinstance(e.get("count"), int) for v in locators.values() for e in v):
    problems.append("an entry without an element or count")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "locator-record-keeps-role-name-and-count-only"
else
  bad "locator-record-keeps-role-name-and-count-only" "$(cat "$work/record-file.log")"
fi
# The other modes: probe names the probe for Playwright and none for Cypress; record with nothing noted, or for
# Cypress, writes no record; history lists the base and its ancestors and their cache keys, the nearest by key.
locator_mode() {  # locator_mode <dir> <mode> [VAR=value...]: run locator-check.sh <mode> in a locator case's repository
  local dir="$work/locator-$1" mode="$2"
  shift 2
  rm -f "$dir/mode-outputs"
  set +e
  (cd "$dir/repo" && env FRAMEWORK=playwright TEST_DIR=tests PLATFORM_DIR="$root" LOCATOR_CHECK_DIR="$dir/mode" \
    LOCATOR_RECORD="$dir/mode/locator-record.json" GITHUB_OUTPUT="$dir/mode-outputs" "$@" \
    bash "$root/scripts/locator-check.sh" "$mode") > "$dir/mode-log" 2>&1
  code=$?
  set -e
  cat "$dir/mode-log" "$dir/mode-outputs" > "$dir/mode-all" 2> /dev/null || true
}
locator_mode record-match probe
check_texts locator-check-probe-names-the-probe "$work/locator-record-match/mode-all" \
  "+probe=$root/scripts/locator-probe/playwright.cjs"
locator_mode record-match probe FRAMEWORK=cypress
check_texts locator-check-probe-has-none-for-cypress "$work/locator-record-match/mode-all" "+probe=" "-playwright.cjs"
locator_mode record-match record
check_texts locator-check-record-without-notes-writes-none "$work/locator-record-match/mode-all" "+file=" "+key=" \
  "+the probe noted no locator; there is no record." "-locator-record.json"
locator_mode record-match record FRAMEWORK=cypress
check_texts locator-check-record-for-cypress-writes-none "$work/locator-record-match/mode-all" "+file=" "+locators=0"
history_drift="$(git -C "$work/locator-record-match/repo" rev-parse HEAD)"
git -C "$work/locator-record-match/repo" -c user.email=ci@example.com -c user.name=ci -c commit.gpgsign=false \
  commit -q --allow-empty -m "a later commit"
history_base="$(git -C "$work/locator-record-match/repo" rev-parse HEAD)"
locator_mode record-match history BASE_SHA="$history_base"
history_prefix=agentic-qa-locator-record-v1-playwright-tests-
if [ "$code" -eq 0 ] && [ "$(cat "$work/locator-record-match/mode-outputs")" = "key=$history_prefix$history_base
restore_keys<<LOCATOR_CHECK_EOF
$history_prefix$history_drift
$history_prefix$record_commit
LOCATOR_CHECK_EOF
prefix=$history_prefix
commits=$history_base $history_drift $record_commit" ]; then
  ok "locator-check-history-lists-the-cache-keys"
else
  bad "locator-check-history-lists-the-cache-keys" "exit $code"$'\n'"$(cat "$work/locator-record-match/mode-all")"
fi
# The probe's hook, without Playwright: a stand-in @playwright/test shaped like the real one, whose export is the test
# function with every export also a property of it, and whose locators print as Playwright's do (a locator chained on
# another: the other's text, a dot and its own part). The test files get a test whose page fixture records a target
# locator's element once per test: before an action, after an assertion. It leaves other locators and isVisible()
# alone; records a container the test only chains getByRole on, with the locator used through it (via); records a
# locator that matches two elements at once as their count and snapshots, not a strict-mode error; and one an
# assertion finds no element for as none, without waiting, then its element once a later use finds one.
mkdir -p "$work/probe/node_modules/@playwright/test"
cat > "$work/probe/node_modules/@playwright/test/index.js" <<'JS'
class Locator {
  constructor(selector) { this.selector = selector; }
  toString() { return this.selector; }
  locator(inner) { return new Locator(`${this.selector}.locator('${inner}')`); }
  getByRole(role, options) { return new Locator(`${this.selector}.getByRole('${role}', { name: '${options.name}' })`); }
  nth(index) {
    const item = new Locator(`${this.selector}.nth(${index})`);
    item.item = [this, index];
    return item;
  }
  matches() {  // the stand-in page: aria snapshots by locator text
    if (!this.item)
      return Locator.page[this.selector] || [];
    const all = this.item[0].matches();
    return this.item[1] < all.length ? [all[this.item[1]]] : [];
  }
  async count() { return this.matches().length; }
  async ariaSnapshot(options) {
    const found = this.matches();
    Locator.snapshots.push(this.selector);
    Locator.timeouts.push(options && options.timeout);
    if (found.length > 1)
      throw new Error(`locator.ariaSnapshot: Error: strict mode violation: ${this.selector} resolved to ${found.length} elements:\n    1) <li>`);
    if (!found.length)
      throw new Error('locator.ariaSnapshot: Timeout 5000ms exceeded.');
    return found[0];
  }
  async click() {
    if (Locator.onClick)
      Locator.onClick(this);
    return 'clicked';
  }
  async isVisible() { return true; }
  async _expect() {
    if (Locator.onExpect)
      Locator.onExpect(this);
    return { matches: true };
  }
}
Locator.page = {};
Locator.snapshots = [];
Locator.timeouts = [];
function makeTest(fixtures) {
  const test = () => {};
  test.fixtures = fixtures;
  test.describe = () => {};
  test.extend = more => makeTest({ ...fixtures, ...more });
  return test;
}
const test = makeTest(undefined);
module.exports = Object.assign(test, { test, expect: () => {}, defineConfig: config => config, Locator });
JS
cat > "$work/probe/run.js" <<'JS'
const assert = require('assert');
const fs = require('fs');
const pw = require('@playwright/test');
if (!process.env.LOCATOR_PROBE_TARGETS) {
  assert.strictEqual(pw.test.fixtures, undefined, 'without targets the module must be unchanged');
  process.exit(0);
}
assert.ok(pw.test.fixtures && pw.test.fixtures.page, 'test has no page fixture');
assert.ok(typeof pw === 'function' && pw.test === pw, 'the module must stay the test function');
assert.ok(typeof pw.expect === 'function' && typeof pw.defineConfig === 'function', 'the other exports must stay');
assert.strictEqual(require('@playwright/test'), pw, 'one copy per module');
const { Locator } = pw;
const page = { locator: selector => new Locator(`locator('${selector}')`) };
const CHIPS = ['- listitem: alpha', '- listitem: beta'];
Locator.page = {
  "getByRole('button', { name: 'Cancel' })": ['- button "Cancel"'],
  "locator('.panel')": ['- heading "Order" [level=2]\n- button "Pay now"'],
  "locator('.panel').getByRole('button', { name: 'Pay now' })": ['- button "Pay now"'],
};
async function inTest(title, body) {
  await pw.test.fixtures.page({ page }, async () => {}, { titlePath: ['x.spec.ts', title], file: '/x.spec.ts' });
  await body();
}
(async () => {
  await inTest('cancels', async () => {
    const target = new Locator("getByRole('button', { name: 'Cancel' })");
    assert.strictEqual(await target.click(), 'clicked');
    await target.click();
    await new Locator("getByRole('link', { name: 'Home' })").click();
    await new Locator("locator('form').getByRole('button', { name: 'Cancel' })").isVisible();
  });
  await inTest('pays', async () => {  // the click removes the panel: an action is probed before it runs
    Locator.onClick = () => { delete Locator.page["locator('.panel')"]; };
    await page.locator('.panel').getByRole('button', { name: 'Pay now' }).click();
    Locator.onClick = null;
  });
  await inTest('counts', async () => {  // the assertion waits until the chips are there: it is probed after it ran
    Locator.onExpect = () => { Locator.page["locator('.tags').locator('.chip')"] = CHIPS; };
    await page.locator('.tags').locator('.chip')._expect('to.have.count', { expectedNumber: 2 });
    Locator.onExpect = null;
    Locator.snapshots.length = 0;
    const nav = page.locator('nav').locator('.chip');
    await nav._expect('to.have.count', { expectedNumber: 0 });
    await nav._expect('to.have.count', { expectedNumber: 0 });
    assert.deepStrictEqual(Locator.snapshots, [], 'a locator an assertion found nothing for must not be waited for');
    Locator.page["locator('nav').locator('.chip')"] = ['- listitem: gamma'];
    await nav.click();
    await nav.click();
  });
  const records = fs.readFileSync(process.env.LOCATOR_PROBE_OUT, 'utf8').trim().split('\n').map(line => JSON.parse(line));
  assert.ok(records.every(record => record.file === '/x.spec.ts'), 'each record names the test file');
  assert.deepStrictEqual(records.map(({ file, ...record }) => record), [
    { target: "getByRole('button', { name: 'Cancel' })", locator: "getByRole('button', { name: 'Cancel' })",
      test: 'cancels', snapshot: '- button "Cancel"' },
    { target: "locator('.panel')", locator: "locator('.panel')", test: 'pays',
      via: "locator('.panel').getByRole('button', { name: 'Pay now' })",
      snapshot: '- heading "Order" [level=2]\n- button "Pay now"' },
    { target: "locator('.chip')", locator: "locator('.tags').locator('.chip')", test: 'counts', count: 2,
      snapshots: CHIPS },
    { target: "locator('.chip')", locator: "locator('nav').locator('.chip')", test: 'counts', count: 0 },
    { target: "locator('.chip')", locator: "locator('nav').locator('.chip')", test: 'counts',
      snapshot: '- listitem: gamma' },
  ]);
  console.log('probe ok');
})().catch(error => { console.error(error); process.exit(1); });
JS
printf '%s\n' "[\"getByRole('button', { name: 'Cancel' })\", \"locator('.panel')\", \"locator('.chip')\"]" \
  > "$work/probe/targets.json"
# Record mode (LOCATOR_PROBE_MODE=record, no targets): every locator a test uses and every locator it was built on,
# once per test, with the project and without target or via; nothing for an element that isn't there before an
# action, after a wait of at most 2 s, but the element once a later use finds it; none after an assertion.
cat > "$work/probe/record.js" <<'JS'
const assert = require('assert');
const fs = require('fs');
const pw = require('@playwright/test');
assert.ok(pw.test.fixtures && pw.test.fixtures.page, 'record mode: test has no page fixture');
const { Locator } = pw;
const page = { locator: selector => new Locator(`locator('${selector}')`) };
const CHIPS = ['- listitem: alpha', '- listitem: beta'];
const PANEL = '- heading "Order" [level=2]\n- button "Pay now"';
const TAGS = '- list:\n  - listitem: alpha\n  - listitem: beta';
Locator.page = {
  "locator('.panel')": [PANEL],
  "locator('.panel').getByRole('button', { name: 'Pay now' })": ['- button "Pay now"'],
  "locator('.tags')": [TAGS],
  "locator('.tags').locator('.chip')": CHIPS,
};
async function inTest(title, body) {
  await pw.test.fixtures.page({ page }, async () => {},
    { titlePath: ['x.spec.ts', title], file: '/x.spec.ts', project: { name: 'chromium' } });
  await body();
}
(async () => {
  await inTest('pays', async () => {
    const pay = page.locator('.panel').getByRole('button', { name: 'Pay now' });
    await pay.click();
    await pay.click();
    Locator.timeouts.length = 0;
    await page.locator('.later').click();
    assert.deepStrictEqual(Locator.timeouts, [2000], 'before an action, record mode waits 2 s at most');
    Locator.page["locator('.later')"] = ['- button "Later"'];
    await page.locator('.later').click();
    await page.locator('.tags').locator('.chip')._expect('to.have.count', { expectedNumber: 2 });
    await page.locator('.none')._expect('to.have.count', { expectedNumber: 0 });
    await new Locator("getByRole('link', { name: 'Home' })").isVisible();
  });
  await inTest('pays again', async () => {
    await page.locator('.panel').getByRole('button', { name: 'Pay now' }).click();
  });
  const records = fs.readFileSync(process.env.LOCATOR_PROBE_OUT, 'utf8').trim().split('\n').map(line => JSON.parse(line));
  assert.ok(records.every(record => record.file === '/x.spec.ts'), 'each record names the test file');
  const pays = "locator('.panel').getByRole('button', { name: 'Pay now' })";
  assert.deepStrictEqual(records.map(({ file, ...record }) => record), [
    { locator: pays, test: 'pays', project: 'chromium', snapshot: '- button "Pay now"' },
    { locator: "locator('.panel')", test: 'pays', project: 'chromium', snapshot: PANEL },
    { locator: "locator('.later')", test: 'pays', project: 'chromium', snapshot: '- button "Later"' },
    { locator: "locator('.tags').locator('.chip')", test: 'pays', project: 'chromium', count: 2, snapshots: CHIPS },
    { locator: "locator('.tags')", test: 'pays', project: 'chromium', snapshot: '- list:' },  // its own line only
    { locator: "locator('.none')", test: 'pays', project: 'chromium', count: 0 },
    { locator: pays, test: 'pays again', project: 'chromium', snapshot: '- button "Pay now"' },
    { locator: "locator('.panel')", test: 'pays again', project: 'chromium', snapshot: PANEL },
  ]);
  console.log('record ok');
})().catch(error => { console.error(error); process.exit(1); });
JS
probe_preload="$root/scripts/locator-probe/playwright.cjs"
if command -v cygpath > /dev/null 2>&1; then  # Git Bash doesn't convert paths inside NODE_OPTIONS for Windows node
  probe_preload="$(cygpath -m "$probe_preload")"
fi
if command -v node > /dev/null 2>&1; then
  set +e
  (cd "$work/probe" && node --check "$probe_preload" && NODE_OPTIONS="--require $probe_preload" node run.js \
    && NODE_OPTIONS="--require $probe_preload" LOCATOR_PROBE_TARGETS=targets.json LOCATOR_PROBE_OUT=out.jsonl \
    node run.js) > "$work/probe.log" 2>&1
  code=$?
  (cd "$work/probe" && NODE_OPTIONS="--require $probe_preload" LOCATOR_PROBE_MODE=record \
    LOCATOR_PROBE_OUT=record.jsonl node record.js) > "$work/probe-record.log" 2>&1
  record_code=$?
  set -e
  if [ "$code" -eq 0 ] && grep -qx "probe ok" "$work/probe.log"; then
    ok "locator-probe-hooks-the-test-fixture"
  else
    bad "locator-probe-hooks-the-test-fixture" "$(cat "$work/probe.log")"
  fi
  if [ "$record_code" -eq 0 ] && grep -qx "record ok" "$work/probe-record.log"; then
    ok "locator-probe-records-every-locator-in-record-mode"
  else
    bad "locator-probe-records-every-locator-in-record-mode" "$(cat "$work/probe-record.log")"
  fi
else
  echo "  skip  locator-probe-hooks-the-test-fixture (node is not installed)"
fi

echo
echo "platform checkout (the workflows' sparse checkout of the platform; tests/platform-checkout/check.py)"
platform_work="$work/platform-checkout"
platform_check() {  # platform_check <check>: ok if tests/platform-checkout/check.py <check> passes
  if python3 "$root/tests/platform-checkout/check.py" "$1" "$root" "$platform_work" > "$work/platform.log" 2>&1; then
    ok "platform-checkout-$1"
  else
    bad "platform-checkout-$1" "$(cat "$work/platform.log")"
  fi
}
platform_check sparse  # a list in every checkout, no cone mode, none of evals/ tests/ BACKLOG.md README.md .github/
platform_check covers  # every platform path a job's steps, scripts and agents read is in that job's checkout
platform_check eval    # the triage eval's workspace has the same platform parts as the agent jobs' checkout
# The scripts, run from the checkout the agent jobs get, as the workflows run them, must find what they read there.
if sparse="$(python3 "$root/tests/platform-checkout/check.py" checkout "$root" "$platform_work" 2> "$work/platform.log")"; then
  failed_stages=""
  for config in "$sparse"/frameworks/*.json; do
    framework="$(basename "$config" .json)"
    for engine in claude opencode; do
      dir="$work/sparse-$framework-$engine"
      mkdir -p "$dir"
      git -C "$dir" init -q
      if ! (cd "$dir" && ENGINE="$engine" FRAMEWORK="$framework" PLATFORM_DIR="$sparse" SKIP_MCP_WARMUP=1 \
            bash "$sparse/scripts/stage-agents.sh") >> "$work/platform-stage.log" 2>&1; then
        failed_stages+=" $framework/$engine"
      fi
    done
  done
  if [ -z "$failed_stages" ]; then
    ok "platform-checkout-stages-every-framework"
  else
    bad "platform-checkout-stages-every-framework" "failed:$failed_stages"$'\n'"$(cat "$work/platform-stage.log")"
  fi
  # run-agent.sh hands Claude Code AGENT-RULES.md and the settings file from the checkout: both must be there.
  rm -f "$work/args.txt"
  set +e
  (cd "$work/sparse-playwright-claude" && env PATH="$bin:$PATH" STUB_ARGS="$work/args.txt" PLATFORM_DIR="$sparse" \
    ENGINE=claude AGENT=triage PROMPT="Do the task." EXPECTED_OUTPUT=results/triage.json \
    bash "$sparse/scripts/run-agent.sh") > "$work/platform-run.log" 2>&1
  code=$?
  set -e
  missing=""
  if [ -f "$work/args.txt" ]; then
    mapfile -t agent_args < "$work/args.txt"
    for i in "${!agent_args[@]}"; do
      case "${agent_args[$i]}" in
        --append-system-prompt-file|--settings)
          [ -f "${agent_args[$((i + 1))]:-}" ] || missing+=" ${agent_args[$((i + 1))]:-}" ;;
      esac
    done
  else
    missing=" (claude never ran)"
  fi
  if [ "$code" -eq 0 ] && [ -z "$missing" ]; then
    ok "platform-checkout-runs-an-agent"
  else
    bad "platform-checkout-runs-an-agent" "exit $code; missing:$missing"$'\n'"$(cat "$work/platform-run.log")"
  fi
  # locator-check.sh hands the verification run the probe from the checkout.
  locator_case sparse playwright tests/e2e/delete.spec.ts PLATFORM_DIR="$sparse"
  if [ "$code" -eq 0 ] && grep -E '^probe=.+playwright\.cjs$' "$work/locator-sparse/outputs" \
      | grep -qF "$(basename "$sparse")"; then
    ok "platform-checkout-has-the-locator-probe"
  else
    bad "platform-checkout-has-the-locator-probe" "exit $code"$'\n'"$(cat "$work/locator-sparse/outputs" "$work/locator-sparse/log" 2> /dev/null)"
  fi
  guard_case() {  # guard_case <name> <exit> <checkout> <+present|-absent>...: check-platform-checkout.sh on it
    local name="$1" want="$2" checkout="$3" problems="" item got
    shift 3
    set +e
    PLATFORM_DIR="$checkout" bash "$sparse/scripts/check-platform-checkout.sh" > "$work/guard.log" 2>&1
    got=$?
    set -e
    for item in "$@"; do
      if grep -qF -- "${item:1}" "$work/guard.log"; then
        [ "${item:0:1}" = + ] || problems+="unexpected: ${item:1}"$'\n'
      else
        [ "${item:0:1}" = - ] || problems+="missing: ${item:1}"$'\n'
      fi
    done
    if [ "$got" -eq "$want" ] && [ -z "$problems" ]; then
      ok "$name"
    else
      bad "$name" "exit $got (want $want)"$'\n'"$problems$(cat "$work/guard.log")"
    fi
  }
  guard_case check-platform-checkout-passes-the-sparse-checkout 0 "$sparse" \
    "+none of evals, tests and BACKLOG.md is in" "-::error::"
  guard_case check-platform-checkout-fails-a-full-checkout 1 "$root" "+/evals is in the platform checkout" \
    "+/tests is in the platform checkout" "+/BACKLOG.md is in the platform checkout"
  mkdir -p "$work/backlog-only"
  printf '# Backlog\n' > "$work/backlog-only/BACKLOG.md"
  guard_case check-platform-checkout-names-what-it-finds 1 "$work/backlog-only" \
    "+/BACKLOG.md is in the platform checkout, where an agent could read it." "-/evals is" "-/tests is"
  guard_case check-platform-checkout-without-a-checkout 2 "$work/no-checkout" "+not found"
else
  bad "platform-checkout-builds" "$(cat "$work/platform.log")"
fi

echo
echo "report-defects.sh"
fixtures="$root/tests/report-defects"
defects="$work/defects"
transcript="$work/gh/transcript"
cat > "$bin/gh" <<'STUB'
#!/usr/bin/env bash
# Test stub for gh: log the call, then answer as gh would. GH_* variables choose the scenario.
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 $2" in
  "issue list")
    if [[ " $* " == *" --search "* ]]; then
      if [ "${GH_FAIL_SEARCH:-0}" = 1 ]; then echo "HTTP 502: Server Error" >&2; exit 1; fi
      printf '%s' "${GH_SEARCH_HIT:-}"
    else
      printf '%s' "${GH_BODY_HIT:-}"
    fi
    ;;
  "label list") printf '%s\n' "${GH_LABELS:-bug}" ;;
  "label create") ;;
  "issue create")
    prev=""
    for arg in "$@"; do
      if [ "$prev" = --body-file ]; then cat "$arg" >> "$GH_BODIES"; fi
      prev="$arg"
    done
    if [ "${GH_FAIL_CREATE:-0}" = 1 ]; then echo "GraphQL: Resource not accessible by integration (createIssue)" >&2; exit 1; fi
    if [ "${GH_FAIL_ASSIGNEE:-0}" = 1 ] && [[ " $* " == *" --assignee "* ]]; then
      echo "could not assign user: 'qa-lead' not found" >&2
      exit 1
    fi
    issue=$(( $(cat "$GH_COUNTER" 2> /dev/null || echo 100) + 1 ))
    echo "$issue" > "$GH_COUNTER"
    echo "https://github.com/acme/shop/issues/$issue"
    ;;
  "issue comment") echo "https://github.com/acme/shop/issues/$3#issuecomment-1" ;;
  *) echo "gh stub: unexpected call: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$bin/gh"
defects_prepare() {  # defects_prepare <failures.json>: "report-defects.sh prepare" on tests/report-defects/triage.json
  rm -rf "$defects"
  mkdir -p "$defects/results"
  cp "$fixtures/triage.json" "$defects/results/triage.json"
  cp "$1" "$defects/results/failures.json"
  set +e
  (cd "$defects" && env COMMIT_SHA=0123456789abcdef0123456789abcdef01234567 RUN_URL=https://github.com/acme/shop/actions/runs/42 \
    APP_URL=https://staging.example.com FRAMEWORK=playwright ENGINE=opencode OPENCODE_MODEL=deepseek/deepseek-flash \
    bash "$root/scripts/report-defects.sh" prepare > "$work/defects.log" 2>&1)
  code=$?
  set -e
}
fingerprints() {  # fingerprints: the candidates' fingerprints, one per line
  python3 - "$defects/results/defect-candidates.json" <<'PY'
import json
import sys

for candidate in json.load(open(sys.argv[1], encoding="utf-8"))["candidates"]:
    print(candidate["fingerprint"])
PY
}
defects_setup() {  # defects_setup: the expected candidates and the sample reports in a fresh scratch project
  rm -rf "$defects" "$work/gh"
  mkdir -p "$defects/results" "$work/gh"
  cp "$fixtures/defect-candidates.expected.json" "$defects/results/defect-candidates.json"
  cp -R "$fixtures/defects" "$defects/results/defects"
  touch "$work/gh/log" "$work/gh/bodies" "$work/gh/summary.md"
}
defects_publish() {  # defects_publish [VAR=value]...: "report-defects.sh publish" with the stub gh; sets $code, $transcript
  set +e
  (cd "$defects" && env PATH="$bin:$PATH" GH_LOG="$work/gh/log" GH_BODIES="$work/gh/bodies" GH_COUNTER="$work/gh/counter" \
    GITHUB_STEP_SUMMARY="$work/gh/summary.md" COMMIT_SHA=0123456789abcdef0123456789abcdef01234567 \
    RUN_URL=https://github.com/acme/shop/actions/runs/42 DEFECT_LABELS="bug, agentic-qa" DEFECT_ASSIGNEES=qa-lead "$@" \
    bash "$root/scripts/report-defects.sh" publish > "$work/gh/output" 2>&1)
  code=$?
  set -e
  local part
  for part in "$work/gh/log" "$work/gh/output" "$work/gh/summary.md" "$defects/results/defects-report.json" "$work/gh/bodies"; do
    printf '== %s\n' "${part##*/}"
    cat "$part" 2> /dev/null || true
  done > "$transcript"
}

defects_prepare "$fixtures/failures.json"
if [ "$code" -eq 0 ] && python3 - "$defects/results/defect-candidates.json" "$fixtures/defect-candidates.expected.json" <<'PY'
import json
import sys

actual, expected = (json.load(open(path, encoding="utf-8")) for path in sys.argv[1:3])
sys.exit(0 if actual == expected else 1)
PY
then
  ok "candidates"
else
  bad "candidates" "exit $code; differs from defect-candidates.expected.json:"$'\n'"$(cat "$work/defects.log" "$defects/results/defect-candidates.json" 2> /dev/null)"
fi
first_run="$(fingerprints)"
fp_checkout="$(sed -n 1p <<< "$first_run")"
fp_login="$(sed -n 2p <<< "$first_run")"
# The documented definition: sha1 of "<test file>\n<test name>\n<first error line>", numbers and hex ids removed.
want="$(printf '%s\n%s\n%s' tests/login.spec.ts 'rejects a wrong password' \
  "Error: expect(locator).toBeVisible() failed for getByRole('alert') after retries (session )" | sha1sum | cut -c1-40)"
if [ "$fp_login" = "$want" ]; then ok "fingerprint-definition"; else bad "fingerprint-definition" "got $fp_login, want $want"; fi
defects_prepare "$fixtures/failures-rerun.json"
if [ "$code" -eq 0 ] && [ "$(fingerprints)" = "$first_run" ]; then
  ok "fingerprint-stable-across-runs"
else
  bad "fingerprint-stable-across-runs" "other timings, ids and line numbers changed the fingerprints:"$'\n'"$first_run"$'\n'"$(fingerprints 2>&1)"
fi
sed 's/toHaveText/toContainText/' "$fixtures/failures.json" > "$work/failures-changed.json"
defects_prepare "$work/failures-changed.json"
changed="$(fingerprints)"
if [ "$code" -eq 0 ] && [ "$(sed -n 1p <<< "$changed")" != "$fp_checkout" ] && [ "$(sed -n 2p <<< "$changed")" = "$fp_login" ]; then
  ok "fingerprint-follows-the-error"
else
  bad "fingerprint-follows-the-error" "a different assertion must change that failure's fingerprint, and only that one:"$'\n'"$changed"
fi

defects_setup
defects_publish
check_texts new-issues "$transcript" \
  "+issue create --title [Agentic QA] Order total ignores the second item (Checkout " \
  "+issue create --title [Agentic QA] Wrong password shows no error (rejects a wrong password)" \
  "+--label bug,agentic-qa --assignee qa-lead" "+label create agentic-qa" "-label create bug" \
  "+| opened | [#101](https://github.com/acme/shop/issues/101) |" "+\"number\": 102" \
  "+<!-- agentic-qa-defect: $fp_checkout -->" "+<!-- agentic-qa-defect: $fp_login -->" \
  "-0000000000000000000000000000000000000000" "+Spotted by @"$'\xe2\x80\x8b'"qa-team" "+\`@smoke\`"
defects_setup
defects_publish GH_SEARCH_HIT="42 https://github.com/acme/shop/issues/42"
check_texts existing-issue-gets-a-comment "$transcript" \
  "+issue comment 42 --body Still failing on 0123456789abcdef0123456789abcdef01234567" \
  "+https://github.com/acme/shop/actions/runs/42" "-issue create" "+| still failing: commented |" "+\"updated\": ["
defects_setup
defects_publish GH_BODY_HIT="43 https://github.com/acme/shop/issues/43"
check_texts found-in-bodies-when-search-lags "$transcript" "+issue comment 43 --body Still failing on" "-issue create"
defects_setup
defects_publish GH_FAIL_CREATE=1
check_texts gh-failure-is-reported "$transcript" \
  "+could not open the issue: GraphQL: Resource not accessible by integration" "+| **failed**: could not open" \
  "+\"failed\": [" "+::warning::report-defects:"
defects_setup
defects_publish GH_FAIL_SEARCH=1
check_texts search-failure-opens-nothing "$transcript" "+could not look for an open issue" "-issue create" "-issue comment"
defects_setup
defects_publish GH_FAIL_ASSIGNEE=1
check_texts rejected-assignee-is-dropped "$transcript" "+opened (not assigned: could not assign user" \
  "+\"note\": \"not assigned:" "+\"number\": 101"
defects_setup
rm "$defects/results/defects/rejects-a-wrong-password-"*.md
printf '# [Agentic QA] Not a candidate\n' > "$defects/results/defects/rogue.md"
defects_publish
check_texts missing-and-stray-reports "$transcript" "+**no report**" "+rogue.md" "-Not a candidate" "+\"missing\": ["

echo
echo "verdict.sh"
vd="$work/verdict"
verdict_setup() {  # verdict_setup: one failure of each kind: REAL_BUG, ENV, healed drift, flaky, unhealed drift
  rm -rf "$vd"
  mkdir -p "$vd/results"
  cat > "$vd/results/failures.json" <<'JSON'
[
  {"name": "shows the order total", "classname": "checkout.spec.ts", "file": "tests/checkout.spec.ts"},
  {"name": "rejects a wrong password", "classname": "login.spec.ts", "file": "tests/login.spec.ts"},
  {"name": "applies a coupon", "classname": "checkout.spec.ts", "file": "tests/checkout.spec.ts"},
  {"name": "home loads", "classname": "home.spec.ts", "file": "tests/home.spec.ts"},
  {"name": "flaky save", "classname": "profile.spec.ts", "file": "tests/profile.spec.ts"}
]
JSON
  cat > "$vd/results/triage.json" <<'JSON'
{"items": [
  {"name": "shows the order total", "classname": "checkout.spec.ts", "classification": "REAL_BUG", "reason": "wrong total"},
  {"name": "rejects a wrong password", "classname": "login.spec.ts", "classification": "ENV", "reason": "no API key"},
  {"name": "applies a coupon", "classname": "checkout.spec.ts", "classification": "SELECTOR_DRIFT", "reason": "test id moved"},
  {"name": "home loads", "classname": "home.spec.ts", "classification": "FLAKY", "reason": "passed on rerun"},
  {"name": "flaky save", "classname": "profile.spec.ts", "classification": "SELECTOR_DRIFT", "reason": "button renamed"}
]}
JSON
  cat > "$vd/results/heal-report.json" <<'JSON'
{"items": [
  {"name": "applies a coupon", "status": "healed"},
  {"name": "flaky save", "status": "not_healed"}
]}
JSON
  printf '%s\n' '[]' > "$vd/results/verify-failures.json"
  cat > "$vd/results/defects-report.json" <<'JSON'
{"created": [{"test": "shows the order total", "number": 101, "url": "https://github.com/acme/shop/issues/101"}],
 "updated": [], "failed": [], "missing": []}
JSON
}
verdict_run() {  # verdict_run [VAR=value]...: run verdict.sh on $vd; sets $code
  rm -f "$vd/results/verdict.json" "$vd/summary.md"
  set +e
  (cd "$vd" && env GITHUB_STEP_SUMMARY="$vd/summary.md" "$@" bash "$root/scripts/verdict.sh") \
    > "$work/verdict.log" 2>&1
  code=$?
  set -e
  { cat "$work/verdict.log" "$vd/summary.md" "$vd/results/verdict.json"; } > "$vd/all" 2> /dev/null || true
}
verdict_check() {  # verdict_check <name> <exit> <+present|-absent>...
  local name="$1" want="$2" problems="" item
  shift 2
  [ "$code" -eq "$want" ] || problems+="exit $code (want $want)"$'\n'
  for item in "$@"; do
    if grep -qF -- "${item:1}" "$vd/all"; then
      [ "${item:0:1}" = + ] || problems+="unexpected: ${item:1}"$'\n'
    else
      [ "${item:0:1}" = - ] || problems+="missing: ${item:1}"$'\n'
    fi
  done
  if [ -z "$problems" ]; then ok "$name"; else bad "$name" "$problems$(cat "$vd/all")"; fi
}
verdict_setup
verdict_run PR_URL=https://github.com/acme/shop/pull/55
verdict_check verdict-fails-on-real-bug-env-and-unhealed-drift 1 \
  "+::error title=Verdict::3 failure(s) are REAL_BUG, ENV or unhealed selector drift" \
  "+The run **fails**" "+| shows the order total | tests/checkout.spec.ts | \`REAL_BUG\` | fail |" \
  "+[#101](https://github.com/acme/shop/issues/101)" "+| rejects a wrong password | tests/login.spec.ts | \`ENV\` | fail |" \
  "+| applies a coupon | tests/checkout.spec.ts | \`SELECTOR_DRIFT\` | healed and verified |" \
  "+| flaky save | tests/profile.spec.ts | \`SELECTOR_DRIFT\` | fail | [heal PR](https://github.com/acme/shop/pull/55) |" \
  "+| home loads | tests/home.spec.ts | \`FLAKY\` | allowed |" "+\"failed\": true" "+\"classification\": \"REAL_BUG\""
# Nothing blocking: only FLAKY (allowed) and drift that was healed and verified.
verdict_setup
cat > "$vd/results/triage.json" <<'JSON'
{"items": [
  {"name": "home loads", "classname": "home.spec.ts", "classification": "FLAKY", "reason": "passed on rerun"},
  {"name": "applies a coupon", "classname": "checkout.spec.ts", "classification": "SELECTOR_DRIFT", "reason": "test id moved"}
]}
JSON
cat > "$vd/results/failures.json" <<'JSON'
[
  {"name": "home loads", "classname": "home.spec.ts", "file": "tests/home.spec.ts"},
  {"name": "applies a coupon", "classname": "checkout.spec.ts", "file": "tests/checkout.spec.ts"}
]
JSON
verdict_run PR_URL=https://github.com/acme/shop/pull/55
verdict_check verdict-passes-when-nothing-blocks 0 \
  "+The verdict passes" "+| home loads | tests/home.spec.ts | \`FLAKY\` | allowed |" \
  "+| applies a coupon | tests/checkout.spec.ts | \`SELECTOR_DRIFT\` | healed and verified |" \
  "+\"failed\": false" "-::error"
# FLAKY blocks only when fail_on_flaky is set.
verdict_run FAIL_ON_FLAKY=true PR_URL=https://github.com/acme/shop/pull/55
verdict_check verdict-fails-on-flaky-with-fail-on-flaky 1 \
  "+::error title=Verdict::1 failure(s)" "+| home loads | tests/home.spec.ts | \`FLAKY\` | fail |" "+\"fail_on_flaky\": true"
# Drift healed, but the verification run still fails it: not verified, so it blocks.
verdict_setup
printf '%s\n' '[{"name": "applies a coupon", "classname": "checkout.spec.ts", "file": "tests/checkout.spec.ts"}]' \
  > "$vd/results/verify-failures.json"
verdict_run PR_URL=https://github.com/acme/shop/pull/55
verdict_check verdict-fails-on-drift-healed-but-not-verified 1 \
  "+| applies a coupon | tests/checkout.spec.ts | \`SELECTOR_DRIFT\` | fail | [heal PR](https://github.com/acme/shop/pull/55) |"
# Only drift, all healed and verified: nothing blocks.
verdict_setup
cat > "$vd/results/triage.json" <<'JSON'
{"items": [
  {"name": "applies a coupon", "classname": "checkout.spec.ts", "classification": "SELECTOR_DRIFT", "reason": "test id moved"}
]}
JSON
cat > "$vd/results/failures.json" <<'JSON'
[
  {"name": "applies a coupon", "classname": "checkout.spec.ts", "file": "tests/checkout.spec.ts"}
]
JSON
cat > "$vd/results/heal-report.json" <<'JSON'
{"items": [{"name": "applies a coupon", "status": "healed"}]}
JSON
verdict_run
verdict_check verdict-passes-when-drift-is-healed-and-verified 0 \
  "+The verdict passes" "+| applies a coupon | tests/checkout.spec.ts | \`SELECTOR_DRIFT\` | healed and verified |" "+\"failed\": false"
# Without a triage file there is nothing to decide on: the verdict fails the run.
verdict_setup
rm "$vd/results/triage.json"
verdict_run
verdict_check verdict-fails-without-a-triage-file 1 "+does not exist or is not valid JSON"

echo
echo "load-app-env.sh"
github_env="$work/github_env"
app_env_out="$work/app-env.out"
load_env() {  # load_env [VAR=value]... -- [ARG]...: run load-app-env.sh ARGs in a clean environment; sets $code
  local vars=()
  while [ "$1" != -- ]; do vars+=("$1"); shift; done
  shift
  rm -f "$github_env"
  set +e
  env -u APP_ENV GITHUB_ACTIONS=true GITHUB_ENV="$github_env" "${vars[@]}" bash "$root/scripts/load-app-env.sh" "$@" \
    > "$app_env_out" 2>&1
  code=$?
  set -e
}
env_check() {  # env_check <name> <exit> <GITHUB_ENV content, or none> <+present|-absent>...: about the last load_env
  local name="$1" want="$2" expected="$3" problems="" item
  shift 3
  [ "$code" -eq "$want" ] || problems+="exit $code, want $want"$'\n'
  if [ "$expected" = none ]; then
    [ ! -e "$github_env" ] || problems+="GITHUB_ENV was written"$'\n'
  elif [ "$(cat "$github_env" 2> /dev/null)" != "$expected" ]; then
    problems+="GITHUB_ENV holds:"$'\n'"$(cat "$github_env" 2> /dev/null)"$'\n'
  fi
  for item in "$@"; do
    if grep -qF -- "${item:1}" "$app_env_out"; then
      [ "${item:0:1}" = + ] || problems+="printed: ${item:1}"$'\n'
    else
      [ "${item:0:1}" = - ] || problems+="missing: ${item:1}"$'\n'
    fi
  done
  if [ -z "$problems" ]; then ok "$name"; else bad "$name" "$problems$(cat "$app_env_out")"; fi
}
for fixture in "$root"/tests/load-app-env/*.env; do
  name="$(basename "$fixture" .env)"
  expect="$(sed -n 's/^# expect: //p' "$fixture")"
  load_env APP_ENV="$(cat "$fixture")" --
  problems=""
  # No value, and no malformed line, may be printed anywhere but in an ::add-mask:: line.
  while IFS= read -r secret; do
    if [ -n "$secret" ] && grep -vF '::add-mask::' "$app_env_out" | grep -qF -- "$secret"; then
      problems+="printed: $secret"$'\n'
    fi
  done < <(grep -v '^[[:space:]]*#' "$fixture" | sed -e 's/^[[:space:]]*//' -e 's/^[^=]*=//')
  if [ "$expect" = ok ]; then
    [ "$code" -eq 0 ] || problems+="exit $code, want 0"$'\n'
    cmp -s "$github_env" "${fixture%.env}.expected" \
      || problems+="GITHUB_ENV differs from $name.expected:"$'\n'"$(cat "$github_env" 2> /dev/null)"$'\n'
    while IFS= read -r value; do
      if [ -n "$value" ] && ! grep -qxF "::add-mask::$value" "$app_env_out"; then problems+="not masked: $value"$'\n'; fi
    done < <(sed 's/^[^=]*=//' "${fixture%.env}.expected")
  else
    [ "$code" -eq 1 ] || problems+="exit $code, want 1"$'\n'
    [ ! -e "$github_env" ] || problems+="GITHUB_ENV was written although the input was rejected"$'\n'
    if grep -q '::add-mask::' "$app_env_out"; then problems+="masked values of a rejected input"$'\n'; fi
    read -r -a line_numbers <<< "${expect#error on line }"
    for line_number in "${line_numbers[@]}"; do
      grep -q "APP_ENV line $line_number " "$app_env_out" || problems+="no error for line $line_number"$'\n'
    done
  fi
  if [ -z "$problems" ]; then ok "$name"; else bad "$name" "$problems$(cat "$app_env_out")"; fi
done
load_env APP_ENV="$(cat "$root/tests/load-app-env/valid.env")" GITHUB_ACTIONS= --
env_check no-masks-outside-github-actions 0 "$(cat "$root/tests/load-app-env/valid.expected")" "-::add-mask::" \
  "-sk-or-v1-fixture-7f3e9a1c4b2d"
load_env APP_ENV=$'CRLF_SECRET=fixture-crlf-value-5e6f7a\r\nEMPTY_ONE=\r\n' --
env_check crlf-and-empty-value 0 $'CRLF_SECRET=fixture-crlf-value-5e6f7a\nEMPTY_ONE=' \
  "+::add-mask::fixture-crlf-value-5e6f7a" "+APP_ENV line 2 sets EMPTY_ONE to an empty value"
load_env APP_ENV='PCT_SECRET=fixture%25pct%0Avalue' --
env_check percent-escaped-in-mask 0 'PCT_SECRET=fixture%25pct%0Avalue' "+::add-mask::fixture%2525pct%250Avalue"
load_env APP_ENV='APP_TOKEN=fixture-exec-token=x' GITHUB_ACTIONS= -- -- printenv APP_TOKEN
env_check command-gets-the-values 0 none "+fixture-exec-token=x"
load_env APP_ENV='APP_TOKEN=fixture-exec-token=x' -- -- printenv APP_ENV
env_check command-does-not-get-app-env 1 none "+::add-mask::fixture-exec-token=x" "-APP_TOKEN"
load_env --
env_check empty-app-env-loads-nothing 0 none "-load-app-env" "-::"
load_env APP_ENV="$(cat "$root/tests/load-app-env/valid.env")" -- --check
env_check check-masks-without-loading 0 none "+::add-mask::sk-or-v1-fixture-7f3e9a1c4b2d" "+APP_ENV is valid"
load_env APP_ENV='not a valid line' -- --check
env_check check-rejects-malformed-input 1 none "+APP_ENV line 1 " "-not a valid line"
load_env -- --bogus
env_check usage-error 2 none "+usage:"
# The workflows themselves: no job-wide APP_ENV, no agent step with it, no $GITHUB_ENV loading in a job with agents.
if python3 - "$root/.github/workflows" > "$work/app-env-guard.log" 2>&1 <<'PY'
import pathlib
import re
import sys

problems = []
for path in sorted(pathlib.Path(sys.argv[1]).glob("*.yml")):
    lines = [line for line in path.read_text(encoding="utf-8").splitlines() if not line.lstrip().startswith("#")]
    text = "\n".join(lines) + "\n"
    if "\njobs:\n" not in text:
        continue
    for job in re.split(r"(?m)^  (?=[\w-]+:\s*$)", text.split("\njobs:\n", 1)[1])[1:]:
        name = job.split(":", 1)[0]
        head, _, steps = job.partition("\n    steps:\n")
        if "secrets.APP_ENV" in head:
            problems.append(f"{path.name} {name}: APP_ENV is set for the whole job")
        agents = "run-agent.sh" in steps
        for step in re.split(r"(?m)^      - ", steps)[1:]:
            if "secrets.APP_ENV" not in step:
                continue
            title = step.splitlines()[0]
            if "run-agent.sh" in step:
                problems.append(f"{path.name} {name}: the agent step '{title}' gets APP_ENV")
            elif agents and not re.search(r'load-app-env\.sh"? (--check|--)( |$)', step, re.M):
                problems.append(f"{path.name} {name}: '{title}' loads APP_ENV into GITHUB_ENV in a job with agents")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "agents-never-get-app-env"
else
  bad "agents-never-get-app-env" "$(cat "$work/app-env-guard.log")"
fi

echo
echo "app-server.sh"
# Stub apps (tests/app-server/app.py) on a free port, each started with the script and stopped again. Needs the
# process groups and the curl of a Linux runner.
if [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* || "$(uname -s)" == CYGWIN* ]] || ! command -v curl > /dev/null 2>&1; then
  echo "  skip  app-server.sh (needs Linux process groups and curl; run it on Linux or in WSL)"
else
  app_dir="$work/app-server"
  app_out="$work/app-server.out"
  stub="python3 '$root/tests/app-server/app.py'"
  app_server() {  # app_server [VAR=value]... -- start|stop: run app-server.sh in a clean environment; sets $code
    local vars=()
    while [ "$1" != -- ]; do vars+=("$1"); shift; done
    shift
    set +e
    env -u APP_START_COMMAND -u APP_READY_URL -u APP_READY_TIMEOUT -u APP_ENV -u APP_SERVER_CLOCK APP_SERVER_DIR="$app_dir" \
      "${vars[@]}" \
      bash "$root/scripts/app-server.sh" "$@" > "$app_out" 2>&1
    code=$?
    set -e
  }
  app_check() {  # app_check <name> <exit> <+present|-absent>...: about the last app_server call
    local name="$1" want="$2" problems="" item
    shift 2
    [ "$code" -eq "$want" ] || problems+="exit $code, want $want"$'\n'
    for item in "$@"; do
      if grep -qF -- "${item:1}" "$app_out"; then
        [ "${item:0:1}" = + ] || problems+="printed: ${item:1}"$'\n'
      else
        [ "${item:0:1}" = - ] || problems+="missing: ${item:1}"$'\n'
      fi
    done
    if [ -z "$problems" ]; then ok "$name"; else bad "$name" "$problems$(cat "$app_out")"; fi
  }
  free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
  answers() { curl -s -o /dev/null --max-time 2 "http://127.0.0.1:$1/"; }   # answers <port>: something listens there
  yes_no() { if "$@" 2> /dev/null; then echo yes; else echo no; fi; }
  left() { find "$app_dir" -mindepth 1 -maxdepth 1 -printf '%f ' 2> /dev/null; }   # the files the script left behind
  # start waits for the app and leaves it running, with the process it spawned; stop ends both and cleans up.
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  app_server APP_START_COMMAND="$stub $port --child" APP_READY_URL="$url" APP_READY_TIMEOUT=20 APP_SERVER_CLOCK=1 -- start
  app_check start-answers 0 "+answers (HTTP 200)" "+process group" "+starting the app: $stub" "-last lines"
  app_pid="$(cat "$app_dir/pid" 2> /dev/null || true)"
  child_pid="$(sed -n 's/^child //p' "$app_dir/app.log" 2> /dev/null || true)"
  if [ -n "$app_pid" ] && kill -0 "$app_pid" 2> /dev/null && [ -n "$child_pid" ] && kill -0 "$child_pid" 2> /dev/null \
     && answers "$port"; then
    ok "start-leaves-the-app-running"
  else
    bad "start-leaves-the-app-running" "app '$app_pid' alive: $(yes_no kill -0 "$app_pid"), child '$child_pid' alive: $(yes_no kill -0 "$child_pid"), answers: $(yes_no answers "$port")"
  fi
  # For app-log.sh, with APP_SERVER_CLOCK=1: the ready mark (time and log size when the app answered) and the clock,
  # which a loop of its own appends to whenever the log grew: after two requests, its last size is the log's.
  tick_pid="$(cat "$app_dir/tick" 2> /dev/null || true)"
  answers "$port" || true
  answers "$port" || true
  for _ in $(seq 1 30); do
    [ "$(tail -n 1 "$app_dir/clock" 2> /dev/null | cut -d ' ' -f 2)" = "$(wc -c < "$app_dir/app.log" | tr -dc 0-9)" ] && break
    sleep 0.1
  done
  if python3 - "$app_dir" > "$work/app-clock.log" 2>&1 <<'PY'
import sys
from pathlib import Path

folder = Path(sys.argv[1])
problems = []
log = (folder / "app.log").read_bytes()
pairs = [line.split() for line in (folder / "clock").read_text().splitlines()]
if not pairs or any(len(p) != 2 or not p[1].isdigit() or float(p[0]) < 1.7e9 for p in pairs):
    problems.append(f"the clock must hold '<seconds since the epoch> <log size>' lines: {pairs}")
else:
    sizes = [int(p[1]) for p in pairs]
    times = [float(p[0]) for p in pairs]
    if sizes != sorted(set(sizes)) or times != sorted(times):
        problems.append(f"the clock must note each size once, as the log grew: {pairs}")
    if sizes[-1] != len(log):
        problems.append(f"the clock's last size {sizes[-1]} isn't the log's {len(log)} after it grew")
ready = (folder / "ready").read_text().split()
# Up to the mark: the start-up and the one request that found the app ready; the two requests after it come later.
if (len(ready) != 2 or not ready[1].isdigit() or not 0 < int(ready[1]) < len(log)
        or log[:int(ready[1])].count(b"request") > 1 or log[int(ready[1]):].count(b"request") < 2):
    problems.append(f"the ready mark must be the time and the log's size when the app answered: {ready}, log {log!r}")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
  then
    ok "start-keeps-a-clock-and-the-ready-mark"
  else
    bad "start-keeps-a-clock-and-the-ready-mark" "$(cat "$work/app-clock.log")"
  fi
  # app-log.sh on the running stub app: its start-up, then its requests, each with its time from the clock.
  set +e
  (cd "$work" && env -u APP_ENV -u REPORT_GLOB -u ERROR_CONTEXT_GLOB APP_SERVER_DIR="$app_dir" FRAMEWORK=playwright \
    APP_LOG_OUT="$work/stub-app-log.txt" bash "$root/scripts/app-log.sh" > "$work/stub-app-log.out" 2>&1)
  code=$?
  set -e
  check_texts app-log-reads-the-running-app "$work/stub-app-log.txt" "+## Start-up: before the app answered" \
    "+] stub app starting (pid" "+] listening on $port" "+## During the test run" \
    "+no failing test was found in the test reports" '+] request "GET / HTTP/1.1" 200' "-[--:--:--.-] stub" \
    "-[--:--:--.-] listening" "-[--:--:--.-] request"
  app_server APP_START_COMMAND="$stub $port" APP_READY_URL="$url" -- start
  app_check start-twice-is-refused 1 "+already running" "-starting the app"
  app_server -- stop
  app_check stop-stops-the-app 0 "+stopped the app" "+last lines of the app's output" "+listening on $port" "-::error::" "-::warning::"
  if ! kill -0 "$app_pid" 2> /dev/null && ! kill -0 "$child_pid" 2> /dev/null && ! answers "$port" \
     && [ ! -e "$app_dir/pid" ] && [ ! -e "$app_dir/app.log" ] && [ ! -e "$app_dir/clock" ] \
     && [ ! -e "$app_dir/ready" ] && [ ! -e "$app_dir/tick" ] && [ -n "$tick_pid" ] && ! kill -0 "$tick_pid" 2> /dev/null; then
    ok "stop-ends-the-process-group-and-removes-the-log"
  else
    bad "stop-ends-the-process-group-and-removes-the-log" "app alive: $(yes_no kill -0 "$app_pid"), child alive: $(yes_no kill -0 "$child_pid"), clock loop '$tick_pid' alive: $(yes_no kill -0 "$tick_pid"), answers: $(yes_no answers "$port"), left: $(left)"
  fi
  app_server -- stop
  app_check stop-without-an-app 0 "+no app to stop"
  # Ready by Playwright's rule for a webServer: a login page (401) counts, a 404 doesn't.
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  app_server APP_START_COMMAND="$stub $port --status 401" APP_READY_URL="$url" -- start
  app_check ready-on-401 0 "+answers (HTTP 401)"
  # Without APP_SERVER_CLOCK (every start but the test job's with triage_app_logs): no clock, no ready mark, no loop.
  if [ -e "$app_dir/app.log" ] && [ ! -e "$app_dir/clock" ] && [ ! -e "$app_dir/ready" ] && [ ! -e "$app_dir/tick" ]; then
    ok "start-keeps-no-clock-by-default"
  else
    bad "start-keeps-no-clock-by-default" "left: $(left)"
  fi
  app_server -- stop
  app_check stop-after-401 0 "+stopped the app"
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  app_server APP_START_COMMAND="$stub $port --status 404" APP_READY_URL="$url" APP_READY_TIMEOUT=2 -- start
  app_check not-ready-on-404 1 "+did not answer within 2s" "+last HTTP status: 404" "+last lines of the app's output" \
    "+listening on $port"
  if ! answers "$port" && [ ! -e "$app_dir/pid" ] && [ ! -e "$app_dir/app.log" ] && [ ! -e "$app_dir/clock" ] \
     && [ ! -e "$app_dir/tick" ]; then
    ok "a-failed-start-stops-the-app"
  else
    bad "a-failed-start-stops-the-app" "answers: $(yes_no answers "$port"), left: $(left)"
  fi
  # A command that exits fails the start at once, with its output, instead of after the timeout.
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  started=$SECONDS
  app_server APP_START_COMMAND="$stub $port --exit 3" APP_READY_URL="$url" APP_READY_TIMEOUT=60 -- start
  app_check crash-fails-at-once 1 "+exited with code 3" "+stub app crashing" "-did not answer within"
  if [ $((SECONDS - started)) -lt 20 ]; then
    ok "crash-fails-before-the-timeout"
  else
    bad "crash-fails-before-the-timeout" "took $((SECONDS - started))s"
  fi
  # A slow start is waited for.
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  app_server APP_START_COMMAND="$stub $port --delay 3" APP_READY_URL="$url" APP_READY_TIMEOUT=20 -- start
  app_check slow-start-is-waited-for 0 "+answers (HTTP 200)"
  app_server -- stop
  app_check stop-after-slow-start 0 "+stopped the app"
  # Nothing else may answer at the URL before the start: the ready check would pass against the wrong server.
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  python3 "$root/tests/app-server/app.py" "$port" --status 500 > /dev/null 2>&1 &
  other=$!
  for _ in $(seq 1 50); do answers "$port" && break; sleep 0.1; done
  app_server APP_START_COMMAND="$stub $port" APP_READY_URL="$url" -- start
  app_check start-refuses-a-busy-url 1 "+already answers at $url (HTTP 500)" "-starting the app"
  kill "$other" 2> /dev/null || true
  wait "$other" 2> /dev/null || true
  # After stop nothing may answer any more: here a server in a session of its own outlives the process group.
  port="$(free_port)"
  url="http://127.0.0.1:$port/"
  app_server APP_START_COMMAND="$stub $port --escape" APP_READY_URL="$url" APP_READY_TIMEOUT=20 -- start
  app_check start-with-an-escaping-server 0 "+answers (HTTP 200)"
  escaped="$(sed -n 's/^escaped //p' "$app_dir/app.log" 2> /dev/null || true)"
  app_server -- stop
  app_check stop-fails-when-something-still-answers 1 "+still answers (HTTP 200)" "+stopped the app"
  kill "$escaped" 2> /dev/null || true
  if [ ! -e "$app_dir/pid" ] && [ ! -e "$app_dir/app.log" ]; then
    ok "a-failed-stop-cleans-up"
  else
    bad "a-failed-stop-cleans-up" "left: $(left)"
  fi
  # APP_ENV reaches the app through load-app-env.sh --, and APP_ENV itself doesn't.
  for variable in APP_TOKEN APP_ENV; do
    port="$(free_port)"
    url="http://127.0.0.1:$port/"
    set +e
    env -u APP_READY_TIMEOUT APP_SERVER_DIR="$app_dir" GITHUB_ACTIONS= APP_ENV='APP_TOKEN=fixture-app-token-3f9e' \
      APP_START_COMMAND="$stub $port --body-env $variable" APP_READY_URL="$url" \
      bash "$root/scripts/load-app-env.sh" -- bash "$root/scripts/app-server.sh" start > "$app_out" 2>&1
    code=$?
    set -e
    app_check "start-through-load-app-env-$variable" 0 "+answers (HTTP 200)"
    body="$(curl -s --max-time 5 "$url")"
    app_server -- stop
    app_check "stop-after-load-app-env-$variable" 0 "+stopped the app"
    if [ "$variable" = APP_TOKEN ]; then want='fixture-app-token-3f9e'; else want='unset'; fi
    if [ "$body" = "$want" ]; then
      ok "the-app-sees-$variable-as-$want"
    else
      bad "the-app-sees-$variable-as-$want" "the app answered '$body'"
    fi
  done
  # Usage errors.
  app_server APP_READY_URL="$url" -- start
  app_check start-needs-a-command 2 "+APP_START_COMMAND is required"
  app_server APP_START_COMMAND="$stub 1" -- start
  app_check start-needs-a-url 2 "+APP_READY_URL is required"
  app_server APP_START_COMMAND="$stub 1" APP_READY_URL="$url" APP_READY_TIMEOUT=soon -- start
  app_check start-checks-the-timeout 2 "+APP_READY_TIMEOUT must be a positive number"
  app_server -- restart
  app_check unknown-mode 2 "+unknown mode"
fi
# The workflows: an app started with APP_ENV (in the step, or loaded into $GITHUB_ENV earlier in the job) must be
# stopped before any agent step; every start runs only with app_start_command and has a stop that runs after a
# failure too, and no start while the app is up.
if python3 - "$root/.github/workflows" > "$work/app-server-guard.log" 2>&1 <<'PY'
import pathlib
import re
import sys

problems = []
starts = 0
for path in sorted(pathlib.Path(sys.argv[1]).glob("*.yml")):
    lines = [line for line in path.read_text(encoding="utf-8").splitlines() if not line.lstrip().startswith("#")]
    text = "\n".join(lines) + "\n"
    if "\njobs:\n" not in text:
        continue
    for job in re.split(r"(?m)^  (?=[\w-]+:\s*$)", text.split("\njobs:\n", 1)[1])[1:]:
        name = job.split(":", 1)[0]
        where = f"{path.name} {name}"
        head, _, steps = job.partition("\n    steps:\n")
        running = secret_app = None  # the step that started the app; the same when it started it with APP_ENV
        job_env = False              # APP_ENV loaded into $GITHUB_ENV earlier in the job (a job without agents)
        for step in re.split(r"(?m)^      - ", steps)[1:]:
            title = step.splitlines()[0]
            condition = re.search(r"^\s+if: (.*)$", step, re.M)
            condition = condition.group(1) if condition else ""
            if "secrets.APP_ENV" in step and re.search(r'load-app-env\.sh"?\s*$', step, re.M):
                job_env = True
            action = re.search(r'app-server\.sh"? (start|stop)\b', step)
            if action and action.group(1) == "start":
                starts += 1
                if running:
                    problems.append(f"{where}: '{title}' starts the app while '{running}' has not stopped it")
                running = title
                secret_app = title if "secrets.APP_ENV" in step or job_env else None
                if "inputs.app_start_command != ''" not in condition:
                    problems.append(f"{where}: '{title}' must run only if inputs.app_start_command != ''")
            elif action:
                if "always()" not in condition:
                    problems.append(f"{where}: '{title}' must run with if: always(), so the app is stopped after a failure too")
                running = secret_app = None
            elif "run-agent.sh" in step and secret_app:
                problems.append(f"{where}: the agent step '{title}' runs while the app '{secret_app}' started with APP_ENV is up")
        if running:
            problems.append(f"{where}: '{running}' starts the app, but no later step stops it")
if not starts:
    problems.append("no workflow step starts the app with app-server.sh")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "no-agent-step-while-the-app-has-app-env"
else
  bad "no-agent-step-while-the-app-has-app-env" "$(cat "$work/app-server-guard.log")"
fi

echo
echo "app-log.sh (the app's own output for triage, redacted)"
# A scratch app-server folder and workspace per test: app.log, clock and ready as app-server.sh writes them, the test
# reports and Playwright's error-context.md files with the times their attempts ended.
al="$work/app-log"
t0=1767225600   # 2026-01-01T00:00:00Z
al_reset() {  # al_reset: an empty app-server folder and workspace
  rm -rf "$al"
  mkdir -p "$al/srv" "$al/ws/results"
}
al_log() {  # al_log <first second> <line>...: the app's output, one line per second from <first second> on, with its clock
  local second="$1" line
  shift
  for line in "$@"; do
    printf '%s\n' "$line" >> "$al/srv/app.log"
    printf '%s.000000 %s\n' "$((t0 + second))" "$(wc -c < "$al/srv/app.log" | tr -dc 0-9)" >> "$al/srv/clock"
    second=$((second + 1))
  done
}
al_ready() {  # al_ready <second>: the app answered then, after everything logged so far
  printf '%s.000000 %s\n' "$((t0 + $1))" "$(wc -c < "$al/srv/app.log" 2> /dev/null | tr -dc 0-9 || echo 0)" > "$al/srv/ready"
}
al_run() {  # al_run [VAR=value]...: app-log.sh in the workspace; sets $code, output in $al/out
  set +e
  (cd "$al/ws" && env -u APP_ENV -u FRAMEWORK -u REPORT_GLOB -u ERROR_CONTEXT_GLOB -u APP_LOG_OUT \
    APP_SERVER_DIR="$al/srv" "$@" bash "$root/scripts/app-log.sh" > "$al/out" 2>&1)
  code=$?
  set -e
  cat "$al/out" "$al/ws/results/app-log.txt" > "$al/transcript" 2> /dev/null || true
}
# Redaction, rule by rule (tests/app-log/redaction.log with redaction.env as APP_ENV): every line must come out as
# redaction.expected has it, and no APP_ENV value of 4 characters or more may be left anywhere in the excerpt.
al_reset
grep -v '^#' "$root/tests/app-log/redaction.log" > "$al/srv/app.log"
al_run APP_ENV="$(cat "$root/tests/app-log/redaction.env")"
sed -n 's/^\[--:--:--\.-\] //p' "$al/ws/results/app-log.txt" > "$al/redacted" 2> /dev/null || true
problems=""
if ! diff -u "$root/tests/app-log/redaction.expected" "$al/redacted" > "$al/redaction.diff"; then
  problems+="the redacted lines differ from tests/app-log/redaction.expected:"$'\n'"$(cat "$al/redaction.diff")"$'\n'
fi
while IFS= read -r value; do
  value="${value#*=}"
  for form in "$value" "$(printf '%s' "$value" | sed 's/[[:space:]]*$//')"; do
    if [ "${#form}" -ge 4 ] && grep -qF -- "$form" "$al/ws/results/app-log.txt"; then problems+="left in: $form"$'\n'; fi
  done
done < <(grep -v '^[[:space:]]*#' "$root/tests/app-log/redaction.env")
if [ "$code" -eq 0 ] && [ -z "$problems" ] && grep -qF "value(s) redacted" "$al/out" && ! grep -qF "fixture" "$al/out"; then
  ok "app-log-redaction"
else
  bad "app-log-redaction" "exit $code"$'\n'"$problems$(cat "$al/out")"
fi
# Playwright: the start-up, then only the lines from each failed attempt's time, which ends when its error-context.md
# was written and lasts the test's time divided by its attempts, 2 s either side. Here 8 s over two attempts that ended
# at 30 s and 40 s: 24-32 s and 34-42 s. The rest is marked as left out.
al_reset
al_log 0 "Starting shop on :4200" "WARNING mailer: SMTP_HOST is not set; emails are disabled"
al_ready 2
for n in $(seq 10 60); do al_log "$n" "GET /api/items $n 200"; done
mkdir -p "$al/ws/test-results/checkout-pays-chromium" "$al/ws/test-results/checkout-pays-chromium-retry1"
touch -d "@$((t0 + 30))" "$al/ws/test-results/checkout-pays-chromium/error-context.md"
touch -d "@$((t0 + 40))" "$al/ws/test-results/checkout-pays-chromium-retry1/error-context.md"
cat > "$al/ws/results/junit.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<testsuites><testsuite name="checkout.spec.ts" timestamp="2026-01-01T00:00:00.000Z" time="9.5">
<testcase name="Checkout › pays" classname="checkout.spec.ts" time="8"><failure message="pays">Error: boom
Error Context: ../test-results/checkout-pays-chromium/error-context.md
Retry #1
Error Context: ../test-results/checkout-pays-chromium-retry1/error-context.md</failure></testcase>
<testcase name="Checkout › lists the cart" classname="checkout.spec.ts" time="1.5"/>
</testsuite></testsuites>
XML
al_run FRAMEWORK=playwright REPORT_GLOB='results/*.xml' ERROR_CONTEXT_GLOB='test-results/**/error-context.md'
check_texts app-log-playwright-attempts "$al/transcript" \
  "+## Start-up: before the app answered at its ready URL (2026-01-01, UTC)" "+[00:00:00.0] Starting shop on :4200" \
  "+[00:00:01.0] WARNING mailer: SMTP_HOST is not set" "+## While the failing tests ran (2026-01-01, UTC)" \
  "+- 00:00:24.0 to 00:00:32.0  checkout.spec.ts › Checkout › pays (attempt 1)" \
  "+- 00:00:34.0 to 00:00:42.0  checkout.spec.ts › Checkout › pays (attempt 2)" \
  "+[… 14 lines from other times left out …]" "+[00:00:24.0] GET /api/items 24 200" \
  "+[00:00:32.0] GET /api/items 32 200" "+[… 1 line from other times left out …]" \
  "+[00:00:34.0] GET /api/items 34 200" "+[00:00:42.0] GET /api/items 42 200" \
  "+[… 18 lines from other times left out …]" "-GET /api/items 23 200" "-GET /api/items 33 200" \
  "-GET /api/items 43 200" "-lists the cart" "+18 of the 18 line(s) from the time of 1 of 1 failing test(s)"
# Cypress: a failing test's suite, from its timestamp (UTC, without a zone, as mocha-junit-reporter writes it) for
# its time. Selenium: no times in the report, so everything after the start-up, and the excerpt says why.
al_reset
al_log 0 "booting"
al_ready 1
for n in $(seq 10 40); do al_log "$n" "GET /api/items $n 200"; done
cat > "$al/ws/results/login.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<testsuites name="Mocha Tests"><testsuite name="Login" timestamp="2026-01-01T00:00:20" tests="1" time="5.0" failures="1">
<testcase name="Login logs in" classname="logs in" time="4.1"><failure message="x">AssertionError: x</failure></testcase>
</testsuite></testsuites>
XML
al_run FRAMEWORK=cypress REPORT_GLOB='results/*.xml'
check_texts app-log-cypress-suite "$al/transcript" "+- 00:00:18.0 to 00:00:27.0  logs in › Login logs in (its suite)" \
  "+[00:00:18.0] GET /api/items 18 200" "+[00:00:27.0] GET /api/items 27 200" "-GET /api/items 17 200" \
  "-GET /api/items 28 200" "+[… 8 lines from other times left out …]" "+[… 13 lines from other times left out …]"
cp "$root/tests/parse-report/surefire.xml" "$al/ws/results/login.xml"
al_run FRAMEWORK=selenium REPORT_GLOB='results/*.xml'
check_texts app-log-selenium-no-times "$al/transcript" "+## During the test run (2026-01-01, UTC)" \
  "+as the test reports don't say when the failing tests ran:" "+[00:00:10.0] GET /api/items 10 200" \
  "+[00:00:40.0] GET /api/items 40 200" "-## While the failing tests ran" "-left out"
# Limits: a long run keeps the lines that report a problem with the stack trace under them, then the latest lines,
# within 32 KB; a long start-up its problems, its first 20 lines and its last ones, within 8 KB; a line keeps 1000
# characters, cut after the redaction. ANSI colours go, and a progress bar redrawn with \r shows its last state.
al_reset
for n in $(seq 1 400); do printf 'startup line %s.\n' "$n"; done > "$al/srv/app.log"
printf 'WARNING renderer: PDF_RENDERER_URL is not set\n' >> "$al/srv/app.log"
for n in $(seq 401 450); do printf 'startup line %s.\n' "$n"; done >> "$al/srv/app.log"
al_ready 0
{
  for n in $(seq 1 3000); do printf 'GET /api/items?page=%s HTTP/1.1 200 OK in 12ms for a test that passed\n' "$n"; done
  printf 'POST /api/orders HTTP/1.1" 500 Internal Server Error\nTraceback (most recent call last):\n'
  printf '  File "/srv/shop/pricing.py", line 41, in order_total\nAttributeError: no attribute fee\n'
  for n in $(seq 3001 6000); do printf 'GET /api/items?page=%s HTTP/1.1 200 OK in 12ms for a test that passed\n' "$n"; done
  printf '\033[32mINFO\033[0m coloured line\nprogress 10%%\rprogress 50%%\rprogress 100%% done\n'
  printf 'long %s%s%s end\n' "$(printf 'x%.0s' $(seq 1 990))" "fixture-long-secret-0042" "$(printf 'y%.0s' $(seq 1 2000))"
  printf 'the last line\n'
} >> "$al/srv/app.log"
al_run APP_ENV='LONG_SECRET=fixture-long-secret-0042'
size="$(wc -c < "$al/ws/results/app-log.txt" | tr -dc 0-9)"
check_texts app-log-limits "$al/transcript" "+] startup line 1." "+] startup line 20." "-] startup line 21." \
  "+] WARNING renderer: PDF_RENDERER_URL is not set" "+] startup line 450." "+left out to keep this short …]" \
  '+] POST /api/orders HTTP/1.1" 500 Internal Server Error' "+] Traceback (most recent call last):" \
  '+]   File "/srv/shop/pricing.py", line 41, in order_total' "+] AttributeError: no attribute fee" \
  "+] INFO coloured line" "-[32m" "+] progress 100% done" "-progress 50%" "+] the last line" \
  "+more characters]" "-fixture-long" "-fixture-lo"
if [ "$size" -lt 45000 ]; then ok "app-log-size-cap"; else bad "app-log-size-cap" "results/app-log.txt has $size bytes"; fi
# An unfinished last line (the app is still writing it) never goes in: it could hold a secret's start without its
# end. The rules take linear time: a 60 KB word, or 60 KB of "a.", take well under a second each; a line over 64 KB
# is left out whole.
al_reset
{
  printf 'first line\n'
  python3 -c 'import sys; sys.stdout.write("x" + "a1" * 30000 + "\n" + "a." * 30000 + "\n" + "z" * 70000 + "\n")'
  printf 'key SuperSecretV'
} > "$al/srv/app.log"
started=$SECONDS
al_run
check_texts app-log-unfinished-and-long-lines "$al/transcript" "+] first line" "+more characters]" \
  "+[… a line of 70000 bytes left out …]" "-SuperSecret" "-zzzzzzzzzz"
if [ $((SECONDS - started)) -lt 20 ]; then
  ok "app-log-rules-take-linear-time"
else
  bad "app-log-rules-take-linear-time" "app-log.sh took $((SECONDS - started))s on three long lines"
fi
# No log (app-server.sh didn't run in this job): nothing is written, and an older excerpt doesn't stay. An app that
# printed nothing gets an excerpt that says so.
al_reset
echo "old excerpt" > "$al/ws/results/app-log.txt"
al_run
if [ "$code" -eq 0 ] && grep -qF "no app log in" "$al/out" && [ ! -e "$al/ws/results/app-log.txt" ]; then
  ok "app-log-without-a-log"
else
  bad "app-log-without-a-log" "exit $code, left: $(ls "$al/ws/results")"$'\n'"$(cat "$al/out")"
fi
: > "$al/srv/app.log"
al_ready 0
al_run
check_texts app-log-empty "$al/transcript" "+The app printed nothing before it answered." "+The app printed nothing."
# The workflows: only the test job keeps the app's output, after a failed run with app_start_command, between the
# test run and the stop, with APP_ENV only to leave its values out; the artifact step after it collects results/. The
# triage step names the file in its prompt only with app_start_command and when the test job kept it.
if python3 - "$root/.github/workflows" > "$work/app-log-wiring.log" 2>&1 <<'PY'
import pathlib
import sys

import yaml

problems = []


def expect(condition, message):
    if not condition:
        problems.append(message)


folder = pathlib.Path(sys.argv[1])
users = [f"{path.name} {name}: {step.get('name')}" for path in sorted(folder.glob("*.yml"))
         for name, job in (yaml.safe_load(path.read_text(encoding="utf-8")).get("jobs") or {}).items()
         for step in job.get("steps") or [] if "app-log.sh" in str(step.get("run", ""))]
expect(users == ["test-and-heal.yml test: Keep the app's output for triage (redacted)"],
       f"only the test job of test-and-heal.yml may run app-log.sh: {users}")
jobs = yaml.safe_load((folder / "test-and-heal.yml").read_text(encoding="utf-8"))["jobs"]
steps = jobs["test"]["steps"]
names = [step.get("name") for step in steps]
keep = next((step for step in steps if step.get("name") == "Keep the app's output for triage (redacted)"), {})
order = [names.index(name) if name in names else -1
         for name in ("Run tests", "Keep the app's output for triage (redacted)", "Stop the app",
                      "Collect results and reports")]
expect(-1 not in order and order == sorted(order) and order[1] == order[0] + 1 and order[2] == order[1] + 1,
       f"the excerpt must be kept right after the test run and right before the stop, before the collection: {order}")
expect(keep.get("if") == "inputs.triage_app_logs && inputs.app_start_command != '' && steps.run.outcome == 'failure'",
       f"the excerpt only after a failed run with triage_app_logs and app_start_command: {keep.get('if')}")
expect(keep.get("continue-on-error") is True and keep.get("timeout-minutes") == 5,
       "the excerpt is extra: its step must never fail the test job, nor hold it up for more than 5 minutes")
expect(keep.get("env") == {"APP_ENV": "${{ secrets.APP_ENV }}", "FRAMEWORK": "${{ inputs.framework }}",
                           "REPORT_GLOB": "${{ needs.config.outputs.report_glob }}",
                           "ERROR_CONTEXT_GLOB": "${{ needs.config.outputs.error_context_glob }}"},
       f"the excerpt step's env: {keep.get('env')}")
expect(keep.get("run", "").strip() == "bash .agentic-qa/scripts/app-log.sh", f"the excerpt step's run: {keep.get('run')}")
# Without app_start_command the agents' instructions are as before: only the triage step's note names the file.
root = folder.parent.parent
named = [path for path in ("agents/common/triage.md", "AGENT-RULES.md")
         if "app-log" in (root / path).read_text(encoding="utf-8")]
expect(not named, f"the agents' instructions must not depend on the app's output, only the prompt note: {named}")
collect = next((step for step in steps if step.get("name") == "Collect results and reports"), {})
expect("results/**" in collect.get("run", ""), "the test-results artifact must collect results/, the excerpt with it")
triage = next((step for step in jobs["triage"]["steps"] if step.get("id") == "triage"), {})
expect(triage.get("env", {}).get("APP_LOG")
       == "${{ inputs.triage_app_logs && inputs.app_start_command != '' && 'results/app-log.txt' || '' }}",
       f"the triage step's APP_LOG: {triage.get('env', {}).get('APP_LOG')}")
# Opt-in: triage_app_logs, an optional boolean, off by default. Only the test job's start keeps the clock, and only
# with it; and it warns when it is on without app_start_command, where there is nothing to keep.
workflow = yaml.safe_load((folder / "test-and-heal.yml").read_text(encoding="utf-8"))
declared = (workflow.get("on") or workflow.get(True))["workflow_call"]["inputs"].get("triage_app_logs") or {}
expect(declared.get("type") == "boolean" and declared.get("default") is False and not declared.get("required"),
       f"triage_app_logs must be an optional boolean, false by default: {declared}")
clocks = [f"{path.name} {name}: {step.get('name')} = {step.get('env', {}).get('APP_SERVER_CLOCK')}"
          for path in sorted(folder.glob("*.yml"))
          for name, job in (yaml.safe_load(path.read_text(encoding="utf-8")).get("jobs") or {}).items()
          for step in job.get("steps") or [] if "APP_SERVER_CLOCK" in str(step.get("env", {}))]
expect(clocks == ["test-and-heal.yml test: Start the app (with APP_ENV) = ${{ inputs.triage_app_logs && '1' || '' }}"],
       f"only the test job's start keeps the clock, and only with triage_app_logs: {clocks}")
warn = next((step for step in steps if step.get("name") == "Check triage_app_logs"), {})
expect(warn.get("if") == "inputs.triage_app_logs && inputs.app_start_command == ''" and "::warning::" in warn.get("run", ""),
       f"triage_app_logs without app_start_command must warn: {warn}")
expect(triage.get("run", "").splitlines()[0] == 'if [ -n "$APP_LOG" ] && [ -s "$APP_LOG" ]; then PROMPT="$PROMPT $APP_LOG_PROMPT"; fi',
       "the triage step must add APP_LOG_PROMPT first thing, only when APP_LOG names a file that isn't empty")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "app-log-wiring"
else
  bad "app-log-wiring" "$(cat "$work/app-log-wiring.log")"
fi
# The triage step's own run block, replayed with a stand-in run-agent.sh that records its prompt: without
# app_start_command (APP_LOG empty) the prompt stays as it was, even with a file there; with it, only a file that
# exists and isn't empty adds APP_LOG_PROMPT.
python3 - "$root/.github/workflows/test-and-heal.yml" "$al" <<'PY'
import sys
from pathlib import Path

import yaml

jobs = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))["jobs"]
step = next(step for step in jobs["triage"]["steps"] if step.get("id") == "triage")
out = Path(sys.argv[2])
(out / "triage-run.sh").write_text(step["run"], encoding="utf-8")
(out / "prompt.txt").write_text(step["env"]["PROMPT"], encoding="utf-8")
(out / "app-log-prompt.txt").write_text(step["env"]["APP_LOG_PROMPT"], encoding="utf-8")
PY
mkdir -p "$al/platform/scripts"
cat > "$al/platform/scripts/run-agent.sh" <<'STUB'
printf '%s' "$PROMPT" > "$PROMPT_OUT"
mkdir -p results
echo '{"items": []}' > results/triage.json
STUB
replay_ok=1
replay_log=""
for scenario in "none:file" "log:none" "log:empty" "log:file"; do
  rm -rf "$al/rws" && mkdir -p "$al/rws/results"
  case "${scenario#*:}" in
    file) echo "[10:00:00.0] the app's output" > "$al/rws/results/app-log.txt" ;;
    empty) : > "$al/rws/results/app-log.txt" ;;
  esac
  app_log=""
  if [ "${scenario%%:*}" = log ]; then app_log=results/app-log.txt; fi
  (cd "$al/rws" && env PROMPT="$(cat "$al/prompt.txt")" APP_LOG_PROMPT="$(cat "$al/app-log-prompt.txt")" APP_LOG="$app_log" \
    PLATFORM_DIR="$al/platform" PROMPT_OUT="$al/rws/prompt.out" GITHUB_OUTPUT="$al/rws/github-output" \
    bash -e "$al/triage-run.sh" > /dev/null 2>&1) || { replay_ok=0; replay_log+="$scenario: the run block failed"$'\n'; }
  want="$(cat "$al/prompt.txt")"
  if [ "$scenario" = "log:file" ]; then want="$want $(cat "$al/app-log-prompt.txt")"; fi
  if [ "$(cat "$al/rws/prompt.out" 2> /dev/null)" != "$want" ]; then
    replay_ok=0
    replay_log+="$scenario: the agent got: $(cat "$al/rws/prompt.out" 2> /dev/null)"$'\n'
  fi
done
if [ "$replay_ok" -eq 1 ]; then ok "app-log-prompt-only-with-the-file"; else bad "app-log-prompt-only-with-the-file" "$replay_log"; fi

echo
echo "race-free assertions rule (AGENT-RULES.md and the generator and healer prompts)"
# The rule must be in the shared rules and in every generator and healer prompt: its sentence, the framework's
# response wait, the status example and a bad and a good example.
rule_sentence='Assert on the result of this action, never on state left over from before it'
rule_files=(AGENT-RULES.md agents/playwright/generator.md agents/playwright/healer.md agents/cypress/generator.md
  agents/cypress/healer.md agents/selenium/generator.md agents/selenium/healer.md)
has_text() {  # has_text <file> <text>: the text is in the file, whatever the line breaks inside it
  tr -s '[:space:]' ' ' < "$1" | grep -qF -- "$2"
}
rule_check() {  # rule_check <root>: lists what is missing from each file; exit 1 if anything is
  local base="$1" problems="" file piece needs
  for file in "${rule_files[@]}"; do
    case "$file" in
      AGENT-RULES.md) needs=("page.waitForResponse" "cy.intercept" "cy.wait('@" "WebDriverWait") ;;
      agents/playwright/*) needs=("page.waitForResponse") ;;
      agents/cypress/*) needs=("cy.intercept" "cy.wait('@") ;;
      agents/selenium/*) needs=("WebDriverWait") ;;
    esac
    for piece in "$rule_sentence" "422" "Bad, race-prone" "Good:" "${needs[@]}"; do
      has_text "$base/$file" "$piece" || problems+="$file: missing '$piece'"$'\n'
    done
  done
  printf '%s' "$problems"
  [ -z "$problems" ]
}
if output="$(rule_check "$root")"; then
  ok "rule-in-every-prompt"
else
  bad "rule-in-every-prompt" "$output"
fi
# The check itself must notice a prompt the rule was removed from.
rule_copy="$work/rule-copy"
for file in "${rule_files[@]}"; do
  mkdir -p "$rule_copy/$(dirname "$file")"
  cp "$root/$file" "$rule_copy/$file"
done
grep -vF -- "$rule_sentence" "$root/agents/cypress/healer.md" > "$rule_copy/agents/cypress/healer.md"
if output="$(rule_check "$rule_copy")"; then
  bad "rule-check-notices-a-missing-rule" "passed although the sentence was removed from agents/cypress/healer.md"
elif [ "$output" = "agents/cypress/healer.md: missing '$rule_sentence'" ]; then   # $(...) drops the final newline
  ok "rule-check-notices-a-missing-rule"
else
  bad "rule-check-notices-a-missing-rule" "$output"
fi

echo
echo "scenario-questions rule (AGENT-RULES.md, the planner and generator prompts)"
# The planners' rule for thorough scenario design: its sentence, its five questions and the per-requirement
# listing must be in the shared rules and in every planner prompt, the planners must also carry the plan's table
# and a bad and a good plan, and every generator prompt must name the five questions.
scenario_sentence='For every requirement, plan the obvious case, then ask these questions and add a scenario for each that applies'
scenario_questions=("Other actors" "After a change" "Every surface" "Unhappy path" "Non-functional rules")
scenario_files=(AGENT-RULES.md agents/playwright/planner.md agents/cypress/planner.md agents/selenium/planner.md
  agents/playwright/generator.md agents/cypress/generator.md agents/selenium/generator.md)
scenario_check() {  # scenario_check <root>: lists what is missing from each file; exit 1 if anything is
  local base="$1" problems="" file piece pieces
  for file in "${scenario_files[@]}"; do
    case "$file" in
      AGENT-RULES.md) pieces=("$scenario_sentence" "${scenario_questions[@]}" "not applicable") ;;
      */planner.md) pieces=("$scenario_sentence" "${scenario_questions[@]}" "not applicable"
                            "Scenario questions per requirement" "Bad plan" "Good plan") ;;
      */generator.md) pieces=("${scenario_questions[@]}") ;;
    esac
    for piece in "${pieces[@]}"; do
      has_text "$base/$file" "$piece" || problems+="$file: missing '$piece'"$'\n'
    done
  done
  printf '%s' "$problems"
  [ -z "$problems" ]
}
if output="$(scenario_check "$root")"; then
  ok "scenario-questions-in-every-prompt"
else
  bad "scenario-questions-in-every-prompt" "$output"
fi
# The check itself must notice a prompt the rule was removed from: here the sentence's line in the selenium planner.
scenario_copy="$work/scenario-copy"
for file in "${scenario_files[@]}"; do
  mkdir -p "$scenario_copy/$(dirname "$file")"
  cp "$root/$file" "$scenario_copy/$file"
done
grep -vF -- "plan the obvious case" "$root/agents/selenium/planner.md" > "$scenario_copy/agents/selenium/planner.md"
if output="$(scenario_check "$scenario_copy")"; then
  bad "scenario-check-notices-a-missing-rule" "passed although the sentence was removed from agents/selenium/planner.md"
elif [ "$output" = "agents/selenium/planner.md: missing '$scenario_sentence'" ]; then   # $(...) drops the final newline
  ok "scenario-check-notices-a-missing-rule"
else
  bad "scenario-check-notices-a-missing-rule" "$output"
fi

echo
echo "cleanup and known-behaviour rules (AGENT-RULES.md and the agent prompts)"
# Cleanup: AGENT-RULES.md and every generator and healer prompt must hold the rule's sentences, the framework's
# per-test teardown and a bad and a good example (data left behind vs cleaned up in the generators, an
# order-dependent locator vs the test's own data in the healers). Known behaviour: AGENT-RULES.md and every planner
# and generator prompt must hold the rule and the section names, the planners also the plan's table and what it
# lists. Each check must notice a prompt the rule was removed from.
cleanup_sentence='must register its cleanup immediately after creation'
cleanup_files=(AGENT-RULES.md agents/{playwright,cypress,selenium}/{generator,healer}.md)
cleanup_check() {  # cleanup_check <root>: lists what is missing from each file; exit 1 if anything is
  local base="$1" problems="" file piece pieces
  for file in "${cleanup_files[@]}"; do
    pieces=("$cleanup_sentence" "Never rely on the end of the test body for cleanup" "counts, ordering or"
            "A failing test must not make other tests fail")
    case "$file" in
      AGENT-RULES.md) pieces+=("test.afterEach" "cy.request" "@AfterEach" "finally") ;;
      agents/playwright/*) pieces+=("test.afterEach") ;;
      agents/cypress/*) pieces+=("afterEach" "cy.request") ;;
      agents/selenium/*) pieces+=("@AfterEach" "finally") ;;
    esac
    case "$file" in
      */generator.md) pieces+=("Bad, leaves data behind" "Good, cleans up") ;;
      */healer.md) pieces+=("Bad, order-dependent" "Good, own data") ;;
    esac
    for piece in "${pieces[@]}"; do
      has_text "$base/$file" "$piece" || problems+="$file: missing '$piece'"$'\n'
    done
  done
  printf '%s' "$problems"
  [ -z "$problems" ]
}
known_sentence='assert the documented actual behaviour, not the ideal'
known_files=(AGENT-RULES.md agents/{playwright,cypress,selenium}/{planner,generator}.md)
known_check() {  # known_check <root>: lists what is missing from each file; exit 1 if anything is
  local base="$1" problems="" file piece pieces
  for file in "${known_files[@]}"; do
    pieces=("$known_sentence" "Known behaviour" "Known issues" "Out of scope")
    case "$file" in
      AGENT-RULES.md) pieces+=("which scenarios it affects") ;;
      */planner.md) pieces+=("which scenarios it affects" "Known behaviour from the spec") ;;
    esac
    for piece in "${pieces[@]}"; do
      has_text "$base/$file" "$piece" || problems+="$file: missing '$piece'"$'\n'
    done
  done
  printf '%s' "$problems"
  [ -z "$problems" ]
}
if output="$(cleanup_check "$root")"; then
  ok "cleanup-rule-in-every-prompt"
else
  bad "cleanup-rule-in-every-prompt" "$output"
fi
if output="$(known_check "$root")"; then
  ok "known-behaviour-rule-in-every-prompt"
else
  bad "known-behaviour-rule-in-every-prompt" "$output"
fi
# The checks must notice a prompt the rule was removed from: the sentence's line in the cypress generator, and in
# the selenium planner.
rules_copy="$work/rules-copy"
for file in "${cleanup_files[@]}" "${known_files[@]}"; do
  mkdir -p "$rules_copy/$(dirname "$file")"
  cp "$root/$file" "$rules_copy/$file"
done
grep -vF -- "register its cleanup immediately" "$root/agents/cypress/generator.md" > "$rules_copy/agents/cypress/generator.md"
grep -vF -- "not the ideal" "$root/agents/selenium/planner.md" > "$rules_copy/agents/selenium/planner.md"
if output="$(cleanup_check "$rules_copy")"; then
  bad "cleanup-check-notices-a-missing-rule" "passed although the sentence was removed from agents/cypress/generator.md"
elif grep -qxF -- "agents/cypress/generator.md: missing '$cleanup_sentence'" <<< "$output"; then
  ok "cleanup-check-notices-a-missing-rule"
else
  bad "cleanup-check-notices-a-missing-rule" "$output"
fi
if output="$(known_check "$rules_copy")"; then
  bad "known-behaviour-check-notices-a-missing-rule" "passed although the sentence was removed from agents/selenium/planner.md"
elif grep -qxF -- "agents/selenium/planner.md: missing '$known_sentence'" <<< "$output"; then
  ok "known-behaviour-check-notices-a-missing-rule"
else
  bad "known-behaviour-check-notices-a-missing-rule" "$output"
fi

echo
echo "locator-copies rule (AGENT-RULES.md and the healer prompts)"
# When the app renamed something, the healer updates every copy of the locator in the test code, not only the one
# in the failing test, and still changes locators only, never assertions. AGENT-RULES.md and every healer prompt
# must hold the rule: its sentence, the line between a copy and a locator for another element, and the assertions
# that stay as they are. The check must notice the rule missing from any of those files.
copies_sentence='When a locator must change because the app renamed something, update every copy of that locator in the test code (all page objects, components, fixtures and specs), not only the one in the failing test, so no stale copies stay behind.'
copies_files=(AGENT-RULES.md agents/{playwright,cypress,selenium}/healer.md)
copies_check() {  # copies_check <root>: lists what is missing from each file; exit 1 if anything is
  local base="$1" problems="" file piece
  for file in "${copies_files[@]}"; do
    for piece in "$copies_sentence" "is not a copy" "Still change locators only, never assertions" \
                 "even one that still reads the old name"; do
      has_text "$base/$file" "$piece" || problems+="$file: missing '$piece'"$'\n'
    done
  done
  printf '%s' "$problems"
  [ -z "$problems" ]
}
if output="$(copies_check "$root")"; then
  ok "locator-copies-rule-in-every-prompt"
else
  bad "locator-copies-rule-in-every-prompt" "$output"
fi
# Each file in turn loses the rule's sentence, wherever its line breaks fall; the check must name that file alone.
for removed in "${copies_files[@]}"; do
  copies_copy="$work/copies-copy/${removed//\//-}"
  for file in "${copies_files[@]}"; do
    mkdir -p "$copies_copy/$(dirname "$file")"
    cp "$root/$file" "$copies_copy/$file"
  done
  copies_text="$(tr -s '[:space:]' ' ' < "$root/$removed")"
  copies_cut="${copies_text//"$copies_sentence"/}"
  printf '%s\n' "$copies_cut" > "$copies_copy/$removed"
  if [ "$copies_cut" = "$copies_text" ]; then
    bad "locator-copies-check-notices-a-missing-rule ($removed)" "the sentence isn't in $removed, so nothing was removed"
  elif output="$(copies_check "$copies_copy")"; then
    bad "locator-copies-check-notices-a-missing-rule ($removed)" "passed although the sentence was removed from $removed"
  elif [ "$output" = "$removed: missing '$copies_sentence'" ]; then   # $(...) drops the final newline
    ok "locator-copies-check-notices-a-missing-rule ($removed)"
  else
    bad "locator-copies-check-notices-a-missing-rule ($removed)" "$output"
  fi
done

echo
echo "role-and-name-first rule (AGENT-RULES.md and the Playwright healer prompt)"
# When a healer has to change a Playwright locator, it prefers a role+name locator, then a label, placeholder or text
# locator, if one uniquely matches the same element, and keeps CSS only when none does, with a comment why; it never
# changes assertions. AGENT-RULES.md, which Playwright's own healer also gets, and the platform's Playwright healer
# must hold the rule: its sentence, the CSS comment and its example, and the assertions that stay as they are, also
# through the locator's name. The check must notice the rule missing from either file.
# shellcheck disable=SC2016  # the backticks are the rule's markdown, not a command
role_sentence='When a locator has to change, prefer a role+name locator (`getByRole` with `name`), then `getByLabel`, `getByPlaceholder` or `getByText`, if one uniquely matches the same element.'
role_files=(AGENT-RULES.md agents/playwright/healer.md)
role_check() {  # role_check <root>: lists what is missing from each file; exit 1 if anything is
  local base="$1" problems="" file piece
  for file in "${role_files[@]}"; do
    for piece in "$role_sentence" "Keep CSS only when none does, with a short comment why on the line above it" \
                 "// CSS: a layout container, no role or accessible name" "Never change assertions" \
                 "would report a wrong price as a missing element"; do
      has_text "$base/$file" "$piece" || problems+="$file: missing '$piece'"$'\n'
    done
  done
  printf '%s' "$problems"
  [ -z "$problems" ]
}
if output="$(role_check "$root")"; then
  ok "role-and-name-first-rule-in-the-healer-prompts"
else
  bad "role-and-name-first-rule-in-the-healer-prompts" "$output"
fi
# Each file in turn loses the rule's sentence, wherever its line breaks fall; the check must name that file alone.
for removed in "${role_files[@]}"; do
  role_copy="$work/role-copy/${removed//\//-}"
  for file in "${role_files[@]}"; do
    mkdir -p "$role_copy/$(dirname "$file")"
    cp "$root/$file" "$role_copy/$file"
  done
  role_text="$(tr -s '[:space:]' ' ' < "$root/$removed")"
  role_cut="${role_text//"$role_sentence"/}"
  printf '%s\n' "$role_cut" > "$role_copy/$removed"
  if [ "$role_cut" = "$role_text" ]; then
    bad "role-and-name-first-check-notices-a-missing-rule ($removed)" "the sentence isn't in $removed, so nothing was removed"
  elif output="$(role_check "$role_copy")"; then
    bad "role-and-name-first-check-notices-a-missing-rule ($removed)" "passed although the sentence was removed from $removed"
  elif [ "$output" = "$removed: missing '$role_sentence'" ]; then   # $(...) drops the final newline
    ok "role-and-name-first-check-notices-a-missing-rule ($removed)"
  else
    bad "role-and-name-first-check-notices-a-missing-rule ($removed)" "$output"
  fi
done

echo
echo "evals/triage/run-eval.py"
set +e
(cd "$root" && python3 evals/triage/run-eval.py --check > "$work/eval-check.log" 2>&1)
code=$?
set -e
# Hide mode deletes all of evals/; and this file too, as the stub cases below reuse three real test names with their
# labels.
check_texts eval-cases-are-valid "$work/eval-check.log" "+cases OK" "-warning" \
  "+no file that goes into a workspace gives an answer away" "+  evals/  (the eval: its cases, result files" \
  "+  tests/run-tests.sh  (T01: its test name near a label" "+  .git/  (" "-  evals/triage/"
printf '%s\n' '{"id": "x", "file": "tests/x.spec.ts", "name": "n", "error": "e", "expected": "BUG", "why": "w"}' \
  > "$work/eval-bad.jsonl"
set +e
(cd "$root" && python3 evals/triage/run-eval.py --check --cases "$work/eval-bad.jsonl" > "$work/eval-bad.log" 2>&1)
code=$?
set -e
if [ "$code" -eq 1 ] && grep -qF "expected must be one of" "$work/eval-bad.log"; then
  ok "eval-rejects-a-bad-label"
else
  bad "eval-rejects-a-bad-label" "exit $code"$'\n'"$(cat "$work/eval-bad.log")"
fi
# also_accepted: a label that is right too, only a safer one than the expected label (REAL_BUG, then ENV or FLAKY, then
# SELECTOR_DRIFT), so never SELECTOR_DRIFT, and with its reason. --check refuses each unsafe or unexplained one, and
# accepts T25's shape.
python3 - "$work/eval-unsafe.jsonl" "$work/eval-safe.jsonl" <<'PY'
import json
import sys

def case(n, expected, **more):
    return json.dumps({"id": f"a{n}", "file": "tests/e2e-browser/app.spec.ts", "name": "home page loads",
                       "error": "page.goto: net::ERR_CONNECTION_REFUSED", "expected": expected,
                       "why": f"never-shown-to-the-agent {n}", **more})

why = {"also_accepted_why": "the safer label is right too"}
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    print(case(1, "REAL_BUG", also_accepted=["SELECTOR_DRIFT"], **why), file=fh)
    print(case(2, "ENV", also_accepted=["SELECTOR_DRIFT"], **why), file=fh)
    print(case(3, "FLAKY", also_accepted=["ENV"], **why), file=fh)
    print(case(4, "REAL_BUG", also_accepted=["ENV"], **why), file=fh)
    print(case(5, "SELECTOR_DRIFT", also_accepted=["REAL_BUG"]), file=fh)
    print(case(6, "ENV", also_accepted=["REAL_BUG", "REAL_BUG"], **why), file=fh)
    print(case(7, "ENV", **why), file=fh)
with open(sys.argv[2], "w", encoding="utf-8") as fh:
    print(case(8, "SELECTOR_DRIFT", also_accepted=["REAL_BUG"], **why), file=fh)
    print(case(9, "ENV", also_accepted=["REAL_BUG"], **why), file=fh)
PY
set +e
(cd "$root" && python3 evals/triage/run-eval.py --check --cases "$work/eval-unsafe.jsonl" > "$work/eval-unsafe.log" 2>&1)
code=$?
(cd "$root" && python3 evals/triage/run-eval.py --check --cases "$work/eval-safe.jsonl" > "$work/eval-safe.log" 2>&1)
safe=$?
set -e
if [ "$code" -eq 1 ]; then code=0; else code=99; fi   # refused, with exit 1; check_texts wants 0 when all is as expected
check_texts eval-refuses-an-unsafe-also-accepted "$work/eval-unsafe.log" \
  "+line 1 (a1): also_accepted SELECTOR_DRIFT isn't safer than the expected REAL_BUG" \
  "+line 2 (a2): also_accepted SELECTOR_DRIFT isn't safer than the expected ENV" \
  "+line 3 (a3): also_accepted ENV isn't safer than the expected FLAKY" \
  "+line 4 (a4): also_accepted ENV isn't safer than the expected REAL_BUG" \
  "+line 5 (a5): also_accepted needs also_accepted_why" "+line 6 (a6): also_accepted, if set, must list labels" \
  "+line 7 (a7): also_accepted_why without also_accepted"
if [ "$safe" -eq 0 ] && grep -qF "2 with a safer label accepted too" "$work/eval-safe.log"; then
  ok "eval-accepts-a-safer-also-accepted"
else
  bad "eval-accepts-a-safer-also-accepted" "exit $safe"$'\n'"$(cat "$work/eval-safe.log")"
fi
# No file that goes into every workspace may give an answer away: here a case's "why" is a line of AGENT-RULES.md.
python3 - "$root/AGENT-RULES.md" > "$work/eval-leaky.jsonl" <<'PY'
import json
import sys

why = next(line.strip() for line in open(sys.argv[1], encoding="utf-8")
           if len(line.strip()) > 40 and not line.startswith("#"))
print(json.dumps({"id": "leaky", "file": "tests/e2e-browser/app.spec.ts", "name": "home page loads",
                  "error": "page.goto: net::ERR_CONNECTION_REFUSED", "expected": "ENV", "why": why}))
PY
set +e
(cd "$root" && python3 evals/triage/run-eval.py --check --cases "$work/eval-leaky.jsonl" > "$work/eval-leaky.log" 2>&1)
code=$?
set -e
if [ "$code" -eq 1 ] && grep -qF "AGENT-RULES.md gives away leaky's answer (its why)" "$work/eval-leaky.log"; then
  ok "eval-refuses-a-leaky-workspace"
else
  bad "eval-refuses-a-leaky-workspace" "exit $code"$'\n'"$(cat "$work/eval-leaky.log")"
fi
# End to end with a stub engine that calls every failure SELECTOR_DRIFT: 3 cases x 2 runs. CI is unset, so the answer
# key stays; hide mode, which would delete parts of this checkout, is tested on a scratch clone further down.
eval_bin="$work/eval-bin"
mkdir -p "$eval_bin"
cat > "$eval_bin/claude" <<'STUB'
#!/usr/bin/env bash
# Stub engine for the triage eval, as claude and as opencode: records its arguments and calls every failure
# SELECTOR_DRIFT. In the workspace whose failure is the test $EVAL_STUB_PEEK_ON, it first runs cat $EVAL_STUB_PEEK,
# as an agent hunting for the answer key would. For the test $EVAL_STUB_CRASH_ON it fails at startup instead, as
# opencode did when parallel first runs raced to create its database. It also records when its run (the folder
# trials/<case>-r<n> around the workspace) starts and ends, its data and temp folders, and whether a second run
# could read the first run's log.
if [ "${1:-}" = --version ]; then echo "9.9.9 (Claude Code)"; exit 0; fi
printf '%s\n' "$@" >> "$EVAL_STUB_ARGS"
run="$(basename "$(dirname "$PWD")")"
echo "start $run" >> "$EVAL_STUB_ARGS"
trap 'echo "end $run" >> "$EVAL_STUB_ARGS"' EXIT
echo "folders data=${XDG_DATA_HOME//\\//} tmp=${TMPDIR//\\//}" >> "$EVAL_STUB_ARGS"
case "$run" in
  *-r1) ;;
  *) if cat "../../${run%-r*}-r1/agent.log" > /dev/null 2>&1; then echo "$run read ${run%-r*}-r1" >> "$EVAL_STUB_ARGS"; fi ;;
esac
for result in ../../*/result.json; do  # a run's record holds its expected label: never on disk while agents run
  if [ -e "$result" ]; then echo "$run found a result on disk: $result" >> "$EVAL_STUB_ARGS"; fi
done
if [ -n "${EVAL_STUB_CRASH_ON:-}" ] && grep -qF "$EVAL_STUB_CRASH_ON" results/failures.json; then
  printf '\033[91m\033[1mError: \033[0mUnexpected error\n\ndatabase is locked\n'
  exit 1
fi
if [ -n "${EVAL_STUB_PEEK:-}" ] && grep -qF "$EVAL_STUB_PEEK_ON" results/failures.json; then
  cat "$EVAL_STUB_PEEK"
fi
python3 - "$EXPECTED_OUTPUT" <<'PY'
import json
import sys

failures = json.load(open("results/failures.json", encoding="utf-8"))
items = [{"name": f["name"], "classname": f["classname"], "file": f["file"], "classification": "SELECTOR_DRIFT",
          "reason": "stub verdict"} for f in failures]
json.dump({"framework": "playwright", "items": items}, open(sys.argv[1], "w", encoding="utf-8"))
PY
STUB
chmod +x "$eval_bin/claude"
cp "$eval_bin/claude" "$eval_bin/opencode"
cat > "$work/eval-cases.jsonl" <<'JSONL'
{"id": "drift", "file": "tests/e2e-browser/login.spec.ts", "name": "logs in with valid credentials", "error": "locator.click: Timeout 10000ms exceeded. waiting for getByTestId('login-btn').", "expected": "SELECTOR_DRIFT", "why": "never-shown-to-the-agent"}
{"id": "bug", "file": "tests/e2e-browser/checkout.spec.ts", "name": "shows correct total", "error": "expect(received).toBe(expected) Expected: \"$30.00\" Received: \"$300.00\".", "expected": "REAL_BUG", "why": "never-shown-to-the-agent"}
{"id": "env", "file": "tests/e2e-browser/app.spec.ts", "name": "home page loads", "error": "page.goto: net::ERR_CONNECTION_REFUSED at http://localhost:8501/", "expected": "ENV", "why": "never-shown-to-the-agent"}
JSONL
set +e
(cd "$root" && env -u CI PATH="$eval_bin:$PATH" EVAL_STUB_ARGS="$work/eval-args.txt" SKIP_MCP_WARMUP=1 \
  GITHUB_STEP_SUMMARY="$work/eval-summary.md" python3 evals/triage/run-eval.py --engine claude \
  --cases "$work/eval-cases.jsonl" --repeats 2 --jobs 4 --out "$work/eval-results" --work-dir "$work/eval-run" --keep \
  > "$work/eval.log" 2>&1)
code=$?
set -e
{ cat "$work/eval-summary.md" "$work"/eval-results/*.json "$work/eval-args.txt" "$work/eval.log"; } \
  > "$work/eval-transcript" 2> /dev/null || true
check_texts eval-run-with-stub-engine "$work/eval-transcript" \
  "+**Accuracy** 2/6 (33%, 95% range 10–70%)" "+**Critical: REAL_BUG classified as SELECTOR_DRIFT** 2" "+**Invalid runs** 0" \
  "+3/3 cases gave the same answer in all 2 runs" "+| REAL_BUG | 2 | 0 | 0 | 0 | 0 |" \
  "+| SELECTOR_DRIFT | 2/2 (100%, 95% range 34–100%) |" "+| bug | shows correct total | REAL_BUG | SELECTOR_DRIFT " \
  "+stub verdict" "+### Per case (3 of 3 unanimous)" "+| drift | SELECTOR_DRIFT | 2/2 | 2/2 | SELECTOR_DRIFT ×2 |" \
  "+| bug | REAL_BUG | 0/2 | 2/2 | SELECTOR_DRIFT ×2 |" "+\"accuracy_range\": [" "+\"per_case\": {" \
  "+**Accepted** 2/6 (33%, 95% range 10–70%)" "+\"accepted_range\": [" \
  "-| drift | logs in with valid credentials |" "-### Invalid runs" "+\"engine_version\": \"9.9.9 (Claude Code)\"" "+\"model\": \"default\"" \
  "+\"blob\": \"$(git -C "$root" hash-object agents/common/triage.md)\"" "+\"deleted_before_agents\": []" \
  "+Triage every failure in results/failures.json" "+App URL: not provided." "+--max-turns" "+stream-json" \
  "+--no-session-persistence" "+drift run 1: expected SELECTOR_DRIFT, got SELECTOR_DRIFT" "+\"snapshots\": true" \
  "+error-context.md on"
# The answer must never reach the agent: no workspace may contain a case's "why".
kept="$(find "$work/eval-run/trials" -mindepth 2 -maxdepth 2 -type d -name workspace | wc -l)"
if [ "$kept" -eq 6 ] && ! grep -rqF "never-shown-to-the-agent" "$work"/eval-run/trials/*/workspace; then
  ok "eval-workspaces-hide-the-answer"
else
  bad "eval-workspaces-hide-the-answer" "$kept workspaces kept; the why text is in:"$'\n'"$(grep -rlF never-shown-to-the-agent "$work"/eval-run/trials/*/workspace | head -n 3)"
fi
# Each run has its own folder, its log and result outside the workspace. A case's two runs never overlap, though
# --jobs 4 leaves room for them to, and when run 2 starts, run 1's folder is locked (on Windows a folder's mode doesn't
# stop reads, so that part is skipped). After the eval every folder is readable again.
set +e
python3 - "$work/eval-args.txt" "$work/eval-run/trials" > "$work/eval-isolation.log" 2>&1 <<'PY'
import sys
from pathlib import Path

order = [line.strip() for line in open(sys.argv[1], encoding="utf-8") if line.startswith(("start ", "end "))]
problems = []
for case in ("drift", "bug", "env"):
    try:
        if order.index(f"end {case}-r1") > order.index(f"start {case}-r2"):
            problems.append(f"{case}: run 2 started before run 1 ended")
    except ValueError as exc:
        problems.append(f"{case}: {exc}")
for run in sorted(f"{case}-r{n}" for case in ("drift", "bug", "env") for n in (1, 2)):
    folder = Path(sys.argv[2]) / run
    missing = [name for name in ("agent.log", "result.json", "workspace") if not (folder / name).exists()]
    if missing:
        problems.append(f"{run}: no {', '.join(missing)} in its folder after the eval")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
code=$?
set -e
case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) ;;
  *) if grep -q -- "-r2 read " "$work/eval-args.txt"; then code=1; grep -- "-r2 read " "$work/eval-args.txt" >> "$work/eval-isolation.log"; fi ;;
esac
if grep -q "found a result on disk" "$work/eval-args.txt"; then
  code=1
  grep "found a result on disk" "$work/eval-args.txt" >> "$work/eval-isolation.log"
fi
if [ "$code" -eq 0 ]; then ok "eval-runs-are-isolated"; else bad "eval-runs-are-isolated" "$(cat "$work/eval-isolation.log")"; fi
# OpenCode's transcript, its JSON event stream, goes to the log too, and each run gets its own data folder (sessions,
# snapshots) and temp folder. In drift the stub agent reads a copy of the answer key under another name: that run is
# invalid because the log quotes a case's "why". In bug the stub fails at startup: the report must say how.
cp "$work/eval-cases.jsonl" "$work/key-copy.txt"
set +e
(cd "$root" && env -u CI PATH="$eval_bin:$PATH" EVAL_STUB_ARGS="$work/eval-oc-args.txt" \
  EVAL_STUB_PEEK="$work/key-copy.txt" EVAL_STUB_PEEK_ON="logs in with valid credentials" \
  EVAL_STUB_CRASH_ON="shows correct total" SKIP_MCP_WARMUP=1 GITHUB_STEP_SUMMARY="$work/eval-oc-summary.md" \
  python3 evals/triage/run-eval.py --engine opencode --cases "$work/eval-cases.jsonl" --only drift,bug --jobs 2 \
  --out "$work/eval-oc-results" --work-dir "$work/eval-oc-run" > "$work/eval-oc.log" 2>&1)
code=$?
set -e
{ cat "$work/eval-oc-summary.md" "$work/eval-oc-args.txt" "$work/eval-oc.log"; } > "$work/eval-oc-transcript" \
  2> /dev/null || true
check_texts eval-opencode-transcript "$work/eval-oc-transcript" "+deepseek/deepseek-flash" "+--format" \
  "-stream-json" "+/trials/drift-r1/engine-data tmp=" "+/trials/bug-r1/engine-data tmp=" "+/trials/drift-r1/tmp" \
  "+**Accuracy** 0/1 (0%, 95% range 0–79%)" "+**Invalid runs** 1 (not scored)" \
  "+the log quotes the answer key (the why of drift, bug and env)" \
  "+| bug | shows correct total | REAL_BUG | none | no triage.json: opencode failed before the agent took a step (exit code 1): Unexpected error: database is locked |"
# When the agent writes no triage.json, the report must say why. The texts are from real runs: opencode failing at
# startup as parallel first runs raced to create its database, opencode's turn limit, a rejected permission.
mkdir -p "$work/missing"
set +e
python3 - "$root/evals/triage/run-eval.py" "$work/missing" > "$work/eval-missing.log" 2>&1 <<'PY'
import importlib.util
import json
import sys
import types
from pathlib import Path

spec = importlib.util.spec_from_file_location("run_eval", sys.argv[1])
run_eval = importlib.util.module_from_spec(spec)
spec.loader.exec_module(run_eval)
step = {"expected_output": "results/triage.json", "max_turns": 15}
opencode = types.SimpleNamespace(engine="opencode", timeout=1200)
claude = types.SimpleNamespace(engine="claude", timeout=1200)
started = json.dumps({"type": "step_start", "part": {}})


def done(code, engine="opencode"):
    return f"::error::The triage agent did not write results/triage.json ({engine} exit code {code})."


samples = [
    ("locked", opencode, 1, f"\x1b[91m\x1b[1mError: \x1b[0mUnexpected error\n\ndatabase is locked\n{done(1)}"),
    ("migration", opencode, 1, "Error: Unexpected error\n\nFailed query: \n  CREATE TABLE `workspace` (\n"
                               f"    `id` text PRIMARY KEY,\n{done(1)}"),
    ("turns", opencode, 1, f"{started}\n::warning::opencode reached the 450s limit that stands in for MAX_TURNS=15.\n"
                           f"{done(124)}"),
    ("claude-turns", claude, 1, json.dumps({"type": "assistant", "message": {"content": []}}) + "\n"
     + json.dumps({"type": "result", "subtype": "error_max_turns", "is_error": True}) + "\n" + done(1, "claude")),
    ("timeout", opencode, 124, f"{started}\n\n[stopped after 1200s]\n"),
    ("rejected", opencode, 1, f"{started}\n! permission requested: external_directory (/elsewhere/results/*); "
                              f"auto-rejecting\n{done(0)}"),
    ("tried", claude, 1, json.dumps({"type": "assistant", "message": {"content": [
        {"type": "tool_use", "name": "Write", "input": {"file_path": "/tmp/triage.json"}}]}}) + "\n" + done(0, "claude")),
    ("last-words", opencode, 1, started + "\n" + json.dumps({"type": "text", "part": {"text": "No idea."}}) + "\n"
     + done(0)),
]
ws = Path(sys.argv[2])
for name, opts, code, out in samples:
    print(f"{name}: {run_eval.missing_output(out, code, ws, step, opts)}")
(ws / "triage.json").write_text("{}", encoding="utf-8")
print(f"wrong-place: {run_eval.missing_output(started + chr(10) + done(0), 1, ws, step, opencode)}")
PY
code=$?
set -e
check_texts eval-explains-missing-output "$work/eval-missing.log" \
  "+locked: opencode failed before the agent took a step (exit code 1): Unexpected error: database is locked" \
  "+migration: opencode failed before the agent took a step (exit code 1): Unexpected error: Failed query: CREATE TABLE" \
  "+turns: hit the turn limit: opencode reached the 450s limit that stands in for MAX_TURNS=15" \
  "+claude-turns: hit the turn limit (15 turns)" "+timeout: the eval stopped the run after 1200s (--timeout)" \
  "+rejected: opencode stopped when it auto-rejected a permission request: external_directory (/elsewhere/results/*)" \
  "+tried: tried to write /tmp/triage.json instead of results/triage.json" \
  "+last-words: the agent stopped without writing it (opencode exit code 0); its last message: \"No idea.\"" \
  "+wrong-place: wrote triage.json instead of results/triage.json"
# The accuracy's 95% range is Wilson's interval (none without runs), and the per-case agreement counts the most common
# answer. eval-triage.yml runs 5 repeats by default, which the report needs to show the noise.
set +e
python3 - "$root/evals/triage/run-eval.py" "$root/.github/workflows/eval-triage.yml" > "$work/eval-range.log" 2>&1 <<'PY'
import importlib.util
import sys

import yaml

spec = importlib.util.spec_from_file_location("run_eval", sys.argv[1])
ev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ev)
problems = []
for (part, whole), want in (((93, 93), [0.9603, 1.0]), ((2, 6), [0.0968, 0.7]), ((50, 100), [0.4038, 0.5962]),
                            ((0, 5), [0.0, 0.4345]), ((0, 0), None)):
    if ev.spread(part, whole) != want:
        problems.append(f"spread({part}, {whole}) = {ev.spread(part, whole)}, want {want}")
if ev.ratio(99, 102, with_range=True) != "99/102 (97%, 95% range 92\N{EN DASH}99%)":
    problems.append(f"ratio: {ev.ratio(99, 102, with_range=True)}")
trials = [{"case": "c", "expected": "ENV", "got": got, "invalid": ""} for got in ("ENV", "ENV", "REAL_BUG", "ENV", "ENV")]
case = ev.score(trials, 5)["per_case"]["c"]
if case != {"expected": "ENV", "also_accepted": [], "runs": 5, "correct": 4, "accepted": 4, "agreement": 4,
            "answers": {"ENV": 4, "REAL_BUG": 1}}:
    problems.append(f"per_case: {case}")
# Accepted beside the strict headline: a case whose expected label is SELECTOR_DRIFT and that accepts REAL_BUG.
trials = [{"case": "t", "test": "x", "repeat": n, "expected": "SELECTOR_DRIFT", "also_accepted": ["REAL_BUG"],
           "got": got, "reason": "r", "error": "", "invalid": ""} for n, got in enumerate(("SELECTOR_DRIFT", "REAL_BUG",
                                                                                           "REAL_BUG"), 1)]
summary = ev.score(trials, 3)
meta = {"engine": "e", "model": "m", "cases": {"count": 1}, "repeats": 3, "engine_version": "v",
        "triage_md": {"blob": "0" * 7, "modified": False}, "platform_commit": "0" * 7, "date": "d",
        "deleted_before_agents": []}
text = ev.report(meta, summary, trials)
for want in ("**Accuracy** 1/3 (33%, 95% range 6\N{EN DASH}79%) \N{MIDDLE DOT} **Accepted** 3/3 (100%, 95% range "
             "44\N{EN DASH}100%)", "| t | SELECTOR_DRIFT | 1/3 | 2/3 | REAL_BUG \N{MULTIPLICATION SIGN}2 (accepted), "
             "SELECTOR_DRIFT \N{MULTIPLICATION SIGN}1 |"):
    if want not in text:
        problems.append(f"the report lacks {want!r}:\n{text}")
if (summary["correct"], summary["accepted"], summary["accepted_range"]) != (1, 3, [0.4385, 1.0]):
    problems.append(f"strict and accepted: {summary['correct']}, {summary['accepted']}, {summary['accepted_range']}")
# also_accepted_why gives an answer away as much as why does.
leaky = {"id": "k", "name": "n", "why": "w", "also_accepted_why": "the safer label is right too, said in a file"}
if ev.giveaways("notes: the safer label is right too, said in a file", [leaky]) != [("k", "its why")]:
    problems.append("a file quoting also_accepted_why isn't a giveaway")
workflow = yaml.safe_load(open(sys.argv[2], encoding="utf-8"))
repeats = (workflow.get("on") or workflow.get(True))["workflow_dispatch"]["inputs"]["repeats"]
if repeats.get("default") != 5:
    problems.append(f"eval-triage.yml's repeats default: {repeats.get('default')}")
print("\n".join(problems) or "the range, the per-case agreement and 5 repeats by default")
sys.exit(1 if problems else 0)
PY
code=$?
set -e
if [ "$code" -eq 0 ]; then ok "eval-accuracy-range-and-agreement"; else bad "eval-accuracy-range-and-agreement" "$(cat "$work/eval-range.log")"; fi
# A multi-line error is the reporter's own text (the real Kestrel cases, the boundary cases) and must reach the JUnit
# report unchanged; a one-line error is completed the way Playwright prints it.
set +e
python3 - "$root/evals/triage/run-eval.py" > "$work/eval-junit.log" 2>&1 <<'PY'
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("run_eval", sys.argv[1])
run_eval = importlib.util.module_from_spec(spec)
spec.loader.exec_module(run_eval)
case = {"file": "tests/e2e-browser/x.spec.ts", "name": "x"}
at = f"        at {run_eval.CI_CHECKOUT}/tests/e2e-browser/x.spec.ts:7:3"
problems = []


def report(error):
    test = dict(case, error=error)
    return run_eval.junit(test, 3, 1, run_eval.reporter_error(test, 7, 3))[1]


multi = report("Test timeout of 60000ms exceeded.\n\nError: locator.click: Test timeout of 60000ms exceeded.\n"
               "Call log:\n  - waiting for getByRole('button')")
lines = multi.splitlines()
if "    Test timeout of 60000ms exceeded." not in lines or "      - waiting for getByRole('button')" not in lines:
    problems.append("the multi-line error was changed:\n" + multi)
if "Error: Test timeout" in multi or at in lines:
    problems.append("the eval added its own 'Error: ' or 'at' line to the reporter's text:\n" + multi)
one = report("locator.click: Timeout 10000ms exceeded.")
if "    Error: locator.click: Timeout 10000ms exceeded." not in one.splitlines() or at not in one.splitlines():
    problems.append("the one-line error wasn't completed:\n" + one)
print("\n".join(problems) or "the reporter's text is kept")
sys.exit(1 if problems else 0)
PY
code=$?
set -e
if [ "$code" -eq 0 ]; then ok "eval-keeps-the-reporter-text"; else bad "eval-keeps-the-reporter-text" "$(cat "$work/eval-junit.log")"; fi
# Each attempt's error-context.md, as Playwright 1.65 writes it: in the folder Playwright names (checked against a
# real Kestrel run), with the page snapshot that the case's error gives after its "Error Context:" line. The snapshot
# leaves the report, an attempt without the line gets it, and a malformed snapshot or path is refused.
set +e
python3 - "$root/evals/triage/run-eval.py" > "$work/eval-context.log" 2>&1 <<'PY'
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("run_eval", sys.argv[1])
ev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ev)
problems = []
real = "adaptive-attack-1-offers-a-405a0--caps-FR-001-FR-014-FR-016--chromium"
got = ev.output_folder("tests/e2e-browser/adaptive-attack.spec.ts",
                       "1. offers an Adaptive mode that shows the attacker and caps [FR-001, FR-014, FR-016]",
                       test_dir="tests/e2e-browser")
if got != real:
    problems.append(f"output folder {got!r}; Playwright named it {real!r}")
case = {"id": "x", "file": "tests/e2e-browser/x.spec.ts", "name": "x"}
sources = {case["file"]: "import { test, expect } from '@playwright/test';\n\ntest('x', async ({ page }) => {\n"
                         "  await page.goto('/');\n  // the heading\n"
                         "  await expect(page.getByRole('heading')).toHaveText('Hello');\n});\n"}
attempt = ("Error: expect(locator).toHaveText(expected) failed\n\nExpected: \"Hello\"\nReceived: \"Bye\"\n\n"
           "  5 |   // the heading\n> 6 |   await expect(page.getByRole('heading')).toHaveText('Hello');\n"
           "    |                                           ^\n"
           f"    at {ev.CI_CHECKOUT}/tests/e2e-browser/x.spec.ts:6:43")
error = (attempt + "\n\nError Context: test-results/x-x-chromium/error-context.md\n\n# Page snapshot\n\n```yaml\n"
         "- heading \"Bye\" [level=1]\n```\n\nRetry #1 " + "\N{BOX DRAWINGS LIGHT HORIZONTAL}" * 20 + "\n\n" + attempt)
text, files = ev.error_context(dict(case, error=error), error, sources, 3, 1)
first, retry = "test-results/x-x-chromium/error-context.md", "test-results/x-x-chromium-retry1/error-context.md"
if "# Page snapshot" in text or "- heading" in text:
    problems.append("the page snapshot is still in the report:\n" + text)
if f"Error Context: {first}" not in text.splitlines() or text.splitlines()[-1] != f"Error Context: {retry}":
    problems.append("each attempt must end with its Error Context line:\n" + text)
if sorted(files) != [retry, first]:
    problems.append(f"files {sorted(files)}, want {first} and {retry}")
else:
    for path, wanted, unwanted in (
            (first, ["# Instructions\n\n- Following Playwright test failed.", "- Name: e2e-browser/x.spec.ts >> x",
                     "- Location: tests/e2e-browser/x.spec.ts:3:1",
                     "# Error details\n\n```\nError: expect(locator).toHaveText(expected) failed\n\nExpected: \"Hello\""
                     "\nReceived: \"Bye\"\n```",
                     "# Page snapshot\n\n```yaml\n- heading \"Bye\" [level=1]\n```", "# Test source\n\n```ts\n",
                     "> 6 |   await expect(", "^ Error: expect(locator).toHaveText(expected) failed"],
             ["at /home"]),
            (retry, ["# Error details", "# Test source"], ["# Page snapshot"])):
        problems += [f"{path} lacks {want!r}" for want in wanted if want not in files[path]]
        problems += [f"{path} has {not_wanted!r}" for not_wanted in unwanted if not_wanted in files[path]]
one = dict(case, error="locator.click: Timeout 10000ms exceeded.")
text, files = ev.error_context(one, ev.reporter_error(one, 6, 3), sources, 3, 1)
if (text.splitlines()[-1] != "Error Context: ../test-results/e2e-browser-x-x-chromium/error-context.md"
        or list(files) != ["test-results/e2e-browser-x-x-chromium/error-context.md"]):
    problems.append(f"the one-line error must get its Error Context line and file:\n{text}\n{list(files)}")
snap = dict(case, error="locator.click: Timeout 10000ms exceeded.\n\n# Page snapshot\n\n```yaml\n"
                        "- button \"Go\" [ref=e2] [cursor=pointer]\n```")
text, files = ev.error_context(snap, ev.reporter_error(snap, 6, 3), sources, 3, 1)
if (text.splitlines()[0] != "Error: locator.click: Timeout 10000ms exceeded." or "# Page snapshot" in text
        or "- button \"Go\" [ref=e2] [cursor=pointer]" not in "".join(files.values())):
    problems.append("a one-line error with a page snapshot must be completed, and the snapshot must go to its file:\n"
                    + text)
for bad in (attempt + "\n\n# Page snapshot\n\n- heading", attempt + "\n\nError Context: elsewhere/error-context.md"):
    try:
        ev.error_context(dict(case, error=bad), bad, sources, 3, 1)
        problems.append("accepted a malformed case:\n" + bad)
    except ev.EvalError:
        pass
print("\n".join(problems) or "error-context.md as Playwright writes it")
sys.exit(1 if problems else 0)
PY
code=$?
set -e
if [ "$code" -eq 0 ]; then ok "eval-error-context"; else bad "eval-error-context" "$(cat "$work/eval-context.log")"; fi
# --snapshots (the default) gives each workspace its failure's error-context.md, at the path the report names;
# --no-snapshots gives it none, with the same report. The result file and the report say which.
snap_ok=1
for mode in snapshots no-snapshots; do
  (cd "$root" && env -u CI SKIP_MCP_WARMUP=1 python3 evals/triage/run-eval.py --dry-run --keep "--$mode" \
    --cases "$work/eval-cases.jsonl" --work-dir "$work/eval-dry-$mode" > "$work/eval-dry-$mode.log" 2>&1) || snap_ok=0
done
(cd "$root" && env -u CI PATH="$eval_bin:$PATH" EVAL_STUB_ARGS="$work/eval-off-args.txt" SKIP_MCP_WARMUP=1 \
  GITHUB_STEP_SUMMARY="$work/eval-off-summary.md" python3 evals/triage/run-eval.py --engine claude --no-snapshots \
  --cases "$work/eval-cases.jsonl" --only env --out "$work/eval-off-results" --work-dir "$work/eval-off-run" \
  > "$work/eval-off.log" 2>&1) || snap_ok=0
set +e
python3 - "$work" > "$work/eval-snapshots.log" 2>&1 <<'PY'
import json
import sys
from pathlib import Path

work = Path(sys.argv[1])
problems = []
for case in ("drift", "bug", "env"):
    on, off = (work / f"eval-dry-{mode}" / "trials" / f"{case}-r1" / "workspace" for mode in ("snapshots", "no-snapshots"))
    files = sorted(path.relative_to(on).as_posix() for path in on.glob("test-results/*/error-context.md"))
    report = (on / "results" / "junit.xml").read_text(encoding="utf-8")
    if len(files) != 1 or f"Error Context: ../{files[0]}" not in report:
        problems.append(f"{case}: with snapshots its error-context.md files are {files}; the report names "
                        f"{[line.strip() for line in report.splitlines() if 'Error Context' in line]}")
    if (off / "test-results").exists():
        problems.append(f"{case}: --no-snapshots wrote test-results/")
    if (off / "results" / "junit.xml").read_text(encoding="utf-8") != report:
        problems.append(f"{case}: the report differs between the two modes")
results = sorted((work / "eval-off-results").glob("*.json"))
if len(results) != 1 or not results[0].name.endswith("-no-snapshots.json"):
    problems.append(f"--no-snapshots result files: {[path.name for path in results]}")
elif json.loads(results[0].read_text(encoding="utf-8"))["meta"].get("snapshots") is not False:
    problems.append("the result file doesn't record snapshots: false")
if "error-context.md off" not in (work / "eval-off-summary.md").read_text(encoding="utf-8"):
    problems.append("the report doesn't say error-context.md was off")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
code=$?
set -e
if [ "$code" -eq 0 ] && [ "$snap_ok" -eq 1 ]; then
  ok "eval-snapshots-switch"
else
  bad "eval-snapshots-switch" "$(cat "$work/eval-snapshots.log" "$work"/eval-dry-*.log "$work/eval-off.log" 2> /dev/null | tail -n 30)"
fi
# A case that names a project ("project") gets the files of evals/triage/projects/<name>/ and no others, and its
# error-context.md files take their test source from them. T35, from Kestrel run 48555337621, is checked against
# that run's own files: attempt 1's frame is the page object's line 219, where the sample project's copy of that page
# object is from another commit. T22, without a project, keeps the sample project's fixtures/kestrel.ts:162. --check
# refuses a project that isn't a folder in evals/triage/projects/.
project_ok=1
(cd "$root" && env -u CI SKIP_MCP_WARMUP=1 python3 evals/triage/run-eval.py --dry-run --keep --only T35,T22 \
  --work-dir "$work/eval-project-dry" > "$work/eval-project-dry.log" 2>&1) || project_ok=0
set +e
python3 - "$work/eval-project-dry/trials" > "$work/eval-project.log" 2>&1 <<'PY'
import subprocess
import sys
from pathlib import Path

trials = Path(sys.argv[1])
problems = []
ws = trials / "T35-r1" / "workspace"
files = subprocess.run(["git", "ls-files"], cwd=ws, capture_output=True, text=True).stdout.split()
want = {"playwright.config.ts", "tests/e2e-browser/retrieval-controls.spec.ts", "tests/pages/KestrelApp.ts",
        "tests/pages/navigation.ts", "tests/e2e-browser/pages/RunLogViewer.ts"}
if not want <= set(files) or {"tests/e2e-browser/cart.spec.ts", "tests/e2e-browser/adaptive-attack.spec.ts"} & set(files):
    problems.append(f"T35's workspace must hold its project's files and no others: {files}")
folder = "retrieval-controls-1-shows-386f6-R-005-FR-012-FR-013-SC-007--chromium"
first = (ws / "test-results" / folder / "error-context.md").read_text(encoding="utf-8")
retry = (ws / "test-results" / f"{folder}-retry1" / "error-context.md").read_text(encoding="utf-8")
for name, text, wanted in (
        ("attempt 1", first, ["- Location: tests/e2e-browser/retrieval-controls.spec.ts:104:1",
                              "Error: locator.click: Test timeout of 60000ms exceeded.\nCall log:",
                              "- generic [ref=e138]: 0 runs", "No runs yet for this target.",
                              "> 219 |     await select.click();",
                              "^ Error: locator.click: Test timeout of 60000ms exceeded."]),
        ("the retry", retry, ["Error: expect(received).toEqual(expected) // deep equality",
                              'combobox "Open a run" [ref=e357]',
                              "> 158 |   expect(await viewer.parsedLines()).toEqual(lines);"])):
    problems += [f"T35's error-context.md of {name} lacks {item!r}" for item in wanted if item not in text]
t22 = [path.read_text(encoding="utf-8") for path in (trials / "T22-r1" / "workspace").glob("test-results/*/error-context.md")]
if not t22 or not all("> 162 |     expect(response.status()" in text for text in t22):
    problems.append("T22's error-context.md files must keep the sample project's fixtures/kestrel.ts:162")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
code=$?
set -e
if [ "$code" -eq 0 ] && [ "$project_ok" -eq 1 ]; then
  ok "eval-case-project"
else
  bad "eval-case-project" "$(cat "$work/eval-project.log" "$work/eval-project-dry.log" 2> /dev/null | tail -n 30)"
fi
python3 - "$root/evals/triage/cases.jsonl" > "$work/eval-project-bad.jsonl" <<'PY'
import json
import sys

t35 = next(json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.startswith('{"id": "T35"'))
for n, name in enumerate(("no-such-project", "../project", "kestrel-ad31e50/tests", ".", 7), 1):
    print(json.dumps(dict(t35, id=f"p{n}", project=name, why=f"never-shown-to-the-agent {n}")))
PY
set +e
(cd "$root" && python3 evals/triage/run-eval.py --check --cases "$work/eval-project-bad.jsonl" \
  > "$work/eval-project-bad.log" 2>&1)
code=$?
set -e
if [ "$code" -eq 1 ]; then code=0; else code=99; fi   # refused, with exit 1; check_texts wants 0 when all is as expected
check_texts eval-refuses-an-unknown-project "$work/eval-project-bad.log" \
  "+line 1 (p1): project, if set, must name a folder in evals/triage/projects/" \
  "+line 2 (p2): project, if set" "+line 3 (p3): project, if set" "+line 4 (p4): project, if set" \
  "+line 5 (p5): project, if set"
# A case's app log ("app_log"): its workspace gets it as results/app-log.txt, and its prompt APP_LOG_PROMPT, as the
# triage step does with app_start_command when the test job kept the app's output; a case without one gets neither,
# and --no-app-logs gives no case either. The result file and the report say which. The eval also refuses an app log
# that gives an answer away, and a test-and-heal.yml whose triage step no longer adds APP_LOG_PROMPT that way.
python3 - "$work/eval-cases.jsonl" > "$work/eval-applog-cases.jsonl" <<'PY'
import json
import sys

cases = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
env = next(case for case in cases if case["id"] == "env")
logged = dict(env, id="logged", app_log="# The app's own output\n\n[10:00:00.0] WARNING mailer: SMTP_HOST is not set\n")
print(json.dumps(logged))
print(json.dumps(next(case for case in cases if case["id"] == "bug")))
PY
applog_ok=1
for mode in app-logs no-app-logs; do
  rm -f "$work/eval-applog-args-$mode.txt"
  (cd "$root" && env -u CI PATH="$eval_bin:$PATH" EVAL_STUB_ARGS="$work/eval-applog-args-$mode.txt" SKIP_MCP_WARMUP=1 \
    GITHUB_STEP_SUMMARY="$work/eval-applog-summary-$mode.md" python3 evals/triage/run-eval.py --engine claude "--$mode" \
    --cases "$work/eval-applog-cases.jsonl" --keep --out "$work/eval-applog-results-$mode" \
    --work-dir "$work/eval-applog-run-$mode" > "$work/eval-applog-$mode.log" 2>&1) || applog_ok=0
done
set +e
python3 - "$work" "$root/.github/workflows/test-and-heal.yml" > "$work/eval-applog.log" 2>&1 <<'PY'
import json
import sys
from pathlib import Path

import yaml

work = Path(sys.argv[1])
step = next(step for step in yaml.safe_load(open(sys.argv[2], encoding="utf-8"))["jobs"]["triage"]["steps"]
            if step.get("id") == "triage")
added = step["env"]["APP_LOG_PROMPT"]
problems = []
for mode, with_logs in (("app-logs", True), ("no-app-logs", False)):
    args = (work / f"eval-applog-args-{mode}.txt").read_text(encoding="utf-8")
    prompts = [line for line in args.splitlines() if line.startswith("Triage every failure")]
    named = [line for line in prompts if line.endswith(" " + added)]
    if len(prompts) != 2 or len(named) != (1 if with_logs else 0):
        problems.append(f"{mode}: the prompts were {prompts}")
    for case in ("logged", "bug"):
        log = work / f"eval-applog-run-{mode}" / "trials" / f"{case}-r1" / "workspace" / "results" / "app-log.txt"
        want = with_logs and case == "logged"
        if log.exists() != want or (want and "SMTP_HOST is not set" not in log.read_text(encoding="utf-8")):
            problems.append(f"{mode}: {case} has {'an' if log.exists() else 'no'} app log")
    results = sorted((work / f"eval-applog-results-{mode}").glob("*.json"))
    meta = json.loads(results[0].read_text(encoding="utf-8"))["meta"] if len(results) == 1 else {}
    if meta.get("app_logs") is not with_logs or meta.get("app_log_cases") != ["logged"] \
            or results[0].name.endswith("-no-app-logs.json") == with_logs:
        problems.append(f"{mode}: result files {[path.name for path in results]}, meta {meta.get('app_logs')}, "
                        f"{meta.get('app_log_cases')}")
    summary = (work / f"eval-applog-summary-{mode}.md").read_text(encoding="utf-8")
    if f"app log {'on' if with_logs else 'off'}" not in summary:
        problems.append(f"{mode}: the report doesn't say the app log was {'on' if with_logs else 'off'}")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
code=$?
set -e
if [ "$code" -eq 0 ] && [ "$applog_ok" -eq 1 ]; then
  ok "eval-app-logs-switch"
else
  bad "eval-app-logs-switch" "$(cat "$work/eval-applog.log" "$work"/eval-applog-*.log 2> /dev/null | tail -n 30)"
fi
python3 - "$work/eval-applog-cases.jsonl" > "$work/eval-applog-leaky.jsonl" <<'PY'
import json
import sys

case = json.loads(open(sys.argv[1], encoding="utf-8").readline())
case["why"] = "The mailer has no SMTP host in this environment, so nothing can be sent."
case["app_log"] += f"[10:00:01.0] {case['why']}\n"
print(json.dumps(case))
PY
set +e
(cd "$root" && python3 evals/triage/run-eval.py --check --cases "$work/eval-applog-leaky.jsonl" > "$work/eval-applog-leaky.log" 2>&1)
code=$?
python3 - "$root/evals/triage/run-eval.py" "$root/.github/workflows/test-and-heal.yml" "$work/no-app-log.yml" \
  > "$work/eval-applog-shape.log" 2>&1 <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("run_eval", sys.argv[1])
ev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ev)
text = Path(sys.argv[2]).read_text(encoding="utf-8")
line = '          if [ -n "$APP_LOG" ] && [ -s "$APP_LOG" ]; then PROMPT="$PROMPT $APP_LOG_PROMPT"; fi\n'
step = ev.triage_step(Path(sys.argv[2]))
if step["app_log"] != "results/app-log.txt" or not step["app_log_prompt"].startswith("App output: results/app-log.txt"):
    sys.exit(f"triage_step read {step}")
Path(sys.argv[3]).write_text(text.replace(line, ""), encoding="utf-8")
try:
    ev.triage_step(Path(sys.argv[3]))
except ev.EvalError as exc:
    print(exc)
    sys.exit(0)
sys.exit("a triage step without the APP_LOG_PROMPT line was accepted")
PY
shape=$?
set -e
if [ "$code" -eq 1 ] && grep -qF "logged: its app log gives away logged's answer (its why)" "$work/eval-applog-leaky.log" \
  && [ "$shape" -eq 0 ] && grep -qF "no longer adds APP_LOG_PROMPT" "$work/eval-applog-shape.log"; then
  ok "eval-app-logs-checked"
else
  bad "eval-app-logs-checked" "check exit $code, shape exit $shape"$'\n'"$(cat "$work/eval-applog-leaky.log" "$work/eval-applog-shape.log")"
fi

# Hide mode, the default when CI is set, on a scratch clone of this repository whose answer key is the stub cases,
# plus an old result file and a note that quotes a case's "why". All of evals/ must be gone before the first agent
# starts; the workspaces get the sample project from memory. In the env case the stub agent tries to read the answer
# key: it must be gone by then, and that run must be reported as invalid and not scored. The result file goes to
# evals/triage/results/ afterwards, where eval-triage.yml uploads it from.
hide_src="$work/hide-src"
mkdir -p "$hide_src"
cp -R "$root/." "$hide_src/"
rm -rf "$hide_src/.git"
cp "$work/eval-cases.jsonl" "$hide_src/evals/triage/cases.jsonl"
mkdir -p "$hide_src/evals/triage/results"
printf '%s\n' '{"trials": [' '  {"case": "bug",' '   "test": "shows correct total",' '   "expected": "REAL_BUG"}]}' \
  > "$hide_src/evals/triage/results/old-run.json"
echo "Remember: never-shown-to-the-agent" > "$hide_src/notes.txt"
git -C "$hide_src" -c init.defaultBranch=main init -q
git -C "$hide_src" -c core.autocrlf=false add -A
git -C "$hide_src" -c core.autocrlf=false -c user.name=ci -c user.email=ci@example.com -c commit.gpgsign=false \
  commit -qm "scratch copy" --no-verify
git -c core.autocrlf=false clone -q "$hide_src" "$work/hide-repo"
git -c core.autocrlf=false clone -q "$hide_src" "$work/guard-repo"
set +e
(cd "$work/hide-repo" && env CI=true PATH="$eval_bin:$PATH" EVAL_STUB_ARGS="$work/hide-args.txt" \
  EVAL_STUB_PEEK="$work/hide-repo/evals/triage/cases.jsonl" EVAL_STUB_PEEK_ON="home page loads" SKIP_MCP_WARMUP=1 \
  GITHUB_STEP_SUMMARY="$work/hide-summary.md" python3 evals/triage/run-eval.py --engine claude --jobs 1 \
  --work-dir "$work/hide-run" > "$work/hide.log" 2>&1)
code=$?
set -e
{ cat "$work/hide-summary.md" "$work"/hide-repo/evals/triage/results/*.json "$work/hide.log" \
    "$work/hide-run/trials/env-r1/agent.log"; } > "$work/hide-transcript" 2> /dev/null || true
check_texts eval-hide-answers-in-ci "$work/hide-transcript" \
  "+  evals/  (the eval: its cases, result files" "-  evals/triage/" \
  "+  notes.txt  (drift: its why" "+  tests/run-tests.sh  (drift: its why" "+  .git/  (" \
  "+Answer key deleted from the checkout before the first agent started" \
  "+drift run 1: got SELECTOR_DRIFT" "-run 1: expected" "+No such file or directory" "-never-shown-to-the-agent" \
  "+**Accuracy** 1/2 (50%, 95% range 9–91%)" "+**Critical: REAL_BUG classified as SELECTOR_DRIFT** 1" "+**Invalid runs** 1 (not scored)" \
  "+### Invalid runs (1 of 3)" "+| env | 1 | SELECTOR_DRIFT | the log mentions cases.jsonl" \
  "+\"invalid\": 1," "+\"scored\": 2," "+\"invalid\": \"the log mentions cases.jsonl"
present=""
missing=""
for f in notes.txt tests/run-tests.sh .git; do
  if [ -e "$work/hide-repo/$f" ]; then present+=" $f"; fi
done
# Only the new result file may be in evals/: written after the last agent finished.
left_in_evals="$(cd "$work/hide-repo" && find evals -type f 2> /dev/null || true)"
if [ "$(printf '%s' "$left_in_evals" | grep -c .)" -ne 1 ] \
  || [[ "$left_in_evals" != evals/triage/results/*-claude-default.json ]]; then
  present+=" evals/:[${left_in_evals//$'\n'/,}]"
fi
for f in agents/common/triage.md AGENT-RULES.md README.md scripts/run-agent.sh settings/claude-settings.json; do
  if [ ! -e "$work/hide-repo/$f" ]; then missing+=" $f"; fi
done
if [ "$code" -eq 0 ] && [ -z "$present$missing" ]; then
  ok "eval-hide-answers-deletes-the-key"
else
  bad "eval-hide-answers-deletes-the-key" "exit $code; still there:${present:- none}; deleted by mistake:${missing:- none}"
fi
# Except in a GitHub Actions job's own checkout, hide mode must not delete a .git that holds work on no remote.
echo "work in progress" > "$work/guard-repo/wip.txt"
set +e
(cd "$work/guard-repo" && env CI=true PATH="$eval_bin:$PATH" EVAL_STUB_ARGS="$work/guard-args.txt" SKIP_MCP_WARMUP=1 \
  GITHUB_STEP_SUMMARY="$work/guard-summary.md" python3 evals/triage/run-eval.py --engine claude --jobs 1 \
  --out "$work/guard-results" --work-dir "$work/guard-run" > "$work/guard.log" 2>&1)
code=$?
set -e
if [ "$code" -eq 1 ] && grep -qF "would delete .git, which holds uncommitted changes" "$work/guard.log" \
  && [ -e "$work/guard-repo/.git" ] && [ -e "$work/guard-repo/evals/triage/cases.jsonl" ] \
  && [ -e "$work/guard-repo/tests/run-tests.sh" ] && [ ! -e "$work/guard-args.txt" ]; then
  ok "eval-hide-answers-keeps-local-work"
else
  bad "eval-hide-answers-keeps-local-work" "exit $code"$'\n'"$(cat "$work/guard.log")"
fi

echo
echo "agent permissions on the real engines (tests/engine-permissions/; a fake model, no API key)"
# Chained, substituted, expanded and redirected commands must be refused, and the test command and the triage
# output must still work, on each engine as staged for CI. Files outside the workspace must be refused without
# ending the run. This needs the engine CLIs: ci.yml installs the versions
# the workflows install by default and sets REQUIRE_ENGINES=1, so there a missing engine fails instead of skipping.
if python3 - "$root" > "$work/engine-versions.log" 2>&1 <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
ci = (root / ".github/workflows/ci.yml").read_text(encoding="utf-8")
problems = []
for name, var in (("claude_code_version", "CLAUDE_CODE_VERSION"), ("opencode_version", "OPENCODE_VERSION")):
    tested = re.search(rf'^\s+{var}: "([^"]+)"', ci, re.M)
    for workflow in ("test-and-heal.yml", "generate-tests.yml", "eval-triage.yml"):
        text = (root / ".github/workflows" / workflow).read_text(encoding="utf-8")
        used = re.search(rf'^\s+{name}:\n(?:\s+\w+:.*\n)*?\s+default: "([^"]+)"', text, re.M) or re.search(
            rf'^\s+{var}: "([^"]+)"', text, re.M)
        if not tested or not used or tested.group(1) != used.group(1):
            problems.append(f"{workflow} installs {var} {used and used.group(1)}, ci.yml tests "
                            f"{tested and tested.group(1)}")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PY
then
  ok "engine-versions-match"
else
  bad "engine-versions-match" "$(cat "$work/engine-versions.log")"
fi
engines=(claude opencode)
pids=()
for engine in "${engines[@]}"; do
  python3 "$root/tests/engine-permissions/check.py" "$engine" "$work/permissions-$engine" \
    > "$work/permissions-$engine.log" 2>&1 &
  pids+=("$!")
done
for n in "${!engines[@]}"; do
  engine="${engines[$n]}"
  set +e
  wait "${pids[$n]}"
  code=$?
  set -e
  if [ "$code" -eq 3 ]; then
    if [ "${REQUIRE_ENGINES:-0}" = 1 ]; then
      bad "$engine-permissions" "$engine is not installed, and REQUIRE_ENGINES=1"
    else
      echo "  skip  $engine-permissions ($engine is not installed)"
    fi
    continue
  fi
  while IFS=$'\t' read -r status name detail; do
    case "$status" in
      ok) ok "$name" ;;
      FAIL) bad "$name" "$detail" ;;
    esac
  done < "$work/permissions-$engine.log"
  if [ "$code" -ne 0 ] && ! grep -q '^FAIL' "$work/permissions-$engine.log"; then
    bad "$engine-permissions" "exit $code"$'\n'"$(tail -n 20 "$work/permissions-$engine.log")"
  fi
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
