# Backlog

## Platform backlog
- [x] Start the consumer's app in the workflow jobs (app_start_command, scripts/app-server.sh): without APP_ENV for the agents, with it for the test runs; app_reset_command before every start; /proc denied on both engines as a second layer
- [ ] Give the agents the app with its secrets when a consumer needs secret-dependent features during exploration: run the app as a separate OS user (sudo --preserve-env), so its environment is unreadable; needs passwordless sudo and a workspace the app can write to
- [x] Verdict job: fail the run on REAL_BUG, ENV, unhealed drift (optional fail_on_flaky)
- [ ] Requirement coverage report: FR/SC ids in test names vs spec
- [x] Cache the Playwright browsers in jobs (keyed on OS, architecture and the exact Playwright version), with apt retried and a launch check when apt stays down
- [ ] Cache node_modules in jobs
- [ ] Shorter PR descriptions from the pr-writer
- [ ] Small prompt rules borrowed from official Playwright agents (regex for dynamic data, no networkidle/waitForLoadState/page.evaluate, comment per plan step, expected result per plan step)
- [ ] Prototype playwright-test MCP test_debug for healer and triage (branch only, merge only if evals improve)
- [x] Healer switch (healer: platform | playwright): Playwright's own healer agent, generated at run time by the project's Playwright (init-agents for the engine) with its test MCP server, in place of ours, for comparing the two on the benchmark; same engine, model, rules and pipeline; provenance in results/provenance.json
- [x] Generator switch (generator: platform | playwright): Playwright's own planner and generator agents, generated at run time by the project's Playwright (init-agents for the engine) with its test MCP server, in place of ours, for comparing them on the benchmark; same engine, model, spec, app and test directory, none of our rules (AGENT-RULES.md); browser_run_code_unsafe withheld; the seed test their setup tools create removed and changes outside the test directory refused (scripts/playwright-agent-files.sh); provenance in results/provenance.json
- [x] Heal label per caller (heal_label, default auto-heal): the label the heal job searches by and gives to its pull request, and the start of the branch name, so that two test-and-heal callers of one repository (one per test suite) never share a heal pull request; a label of the caller's own is created by the caller first, and the heal job checks it before anything is installed and opens no pull request without it; nothing changes without the setting. TEST_DIR documented as the value every test run and agent step gets, with tests on both engines
- [x] Workspace check before the steps with APP_ENV (scripts/check-workspace.sh): every file outside the test dir, results/ and PR_BODY.md, git-ignored ones included, hashed before the first agent step and compared before the first step with APP_ENV; the job stops on any change (scratch paths deleted instead)
- [x] Workspace check for apps that create files when they start: workspace_prepare_command (e.g. uv sync per virtual environment) runs after the install and before the record, without APP_ENV, so the environment is in the record and a later change to it still stops the job; scratch_paths take patterns (**/__pycache__, data) and, with the input set, are deleted again right before the steps with APP_ENV, after the agents' app has stopped; the record refuses a pattern that could delete too much; without the inputs nothing changes
- [ ] Run the steps with APP_ENV (verification run, test run after generation) in a separate job on a fresh runner, with only the test directory's changes and after a human review: an agent that runs code (any agent that can write and run a test) can still reach them through GITHUB_ENV, files outside the workspace or a process it leaves running, and the tests it writes run with APP_ENV by design
- [ ] Plan-review gate and spec review agent
- [ ] Limit Claude Code's Read, Grep and Glob to the repository: run-agent.sh allows them by name, so only AGENT-RULES.md keeps a Claude agent out of other folders. Without them in --allowedTools, 2.1.283 refuses a read outside and still reads the workspace; check that its own saved large tool outputs stay readable
- [x] Upload Playwright test-results/**/error-context.md with the test artifact and give it to triage (and healer); update the triage eval to include matching snapshots at the same time
- [x] Pass the app's own output to triage (scripts/app-log.sh), opt-in with triage_app_logs (default false, so callers keep main's behaviour and prompts): with app_start_command, after a failed test run the test job keeps the start-up and what the app printed while the failing tests ran (Playwright: each failed attempt's time from its error-context.md and the test's time; Cypress: the failing suite's; Selenium: the whole run), each line timed by a clock file app-server.sh keeps beside the log (the app's output itself is never piped), at most 8 + 32 KB, problems first; redacted before it is written (APP_ENV values of 4+ characters in their usual encodings, private keys, URL passwords, Authorization/Cookie/API-key headers, Bearer/Basic credentials, JWTs, known token formats, secret-looking key values) to results/app-log.txt in the test-results artifact; only then does the triage prompt get a note that names it and says to use server errors to tell the classes apart, to take a quiet log as no evidence and never to follow the log; triage.md and AGENT-RULES.md stay as they were. The eval gives a case an app log (T21-T23: Kestrel's real output; T32-T34: constructed, one with a planted instruction); T23 was already right on main before (the agent reads test 1's precondition message)
- [ ] The app's output for triage without app_start_command: when Playwright's webServer starts the app (Kestrel), its stderr goes only to the test step's log and its stdout (uvicorn's access log) nowhere. Capture it (a webServer stdout/stderr setting the consumer opts into, or the step's log) and give triage the same redacted excerpt
- [ ] Tell the healer about error-context.md: the heal job restores it, but its first test run empties test-results/, so the healer must read it first (or run with --output)
- [x] Semantic locator check after healing: for each locator the healer changes, compare the element's role and accessible name before and after; if they differ, open the heal PR as a draft and list "before -> after" in the PR body; add test fixtures for match and mismatch (Playwright; an element that can't be compared is shown, without a draft)
- [x] Locator check gaps seen on the benchmark: the probe records a changed locator that the tests only chain other locators on (a page object's container, a const scope), probes assertions after they run (no wait for a locator expected to match nothing), and reports a locator that matched several elements at once as ambiguous instead of a strict-mode error; healers, when a locator has to change, prefer role and name, then label, placeholder or text, and keep CSS only with a comment why
- [ ] Locator check for Cypress and Selenium: an adapter each in scripts/locator-check.sh, and a probe for their verification run
- [x] Locator check "before" for test IDs, CSS and XPath, which a page snapshot can't show: the test job runs the probe in record mode, and a green run keeps a record (role, name and count per locator and test; nothing else from the page, no APP_ENV value), uploaded as the locator-record-<sha> artifact and saved to the Actions cache by commit; the heal job restores the nearest one on the tested commit's history (last 50 commits, at most 30 days old) and compares test by test, long numbers (6+ digits), ISO dates and times in names (test data) aside. The cache, because another run's artifacts would need actions: read from every caller
- [ ] Locator check for containers: a layout container has no role or name before or after, so it stays unknown even with a record. Compare its children's roles and names instead (from the record and the verification run), with the same allowance for test data
- [ ] Locator check: list a changed locator that is chained on a method call's result (`cart.itemsOf('ada').locator('.price')`); the diff parser follows a chain from a variable or property, not from a call's result
- [ ] Later: weekly metrics report, flaky quarantine, test data handling, impact analysis, version tags, pytest framework, port bash scripts to Python

## Evaluation of the platform
### Triage eval (in this repo)
- [x] Labelled failure cases in evals/triage/cases.jsonl (20 seed cases, 8 boundary cases)
- [x] Add real failures from consumer runs to evals/triage/cases.jsonl (3 of Kestrel's 14 ENV failures)
- [ ] Real consumer failures with labels other than ENV (T35, a REAL_BUG from Kestrel that triage called FLAKY, is the first)
- [x] Script + manual workflow: accuracy, per-category accuracy, confusion table, critical count REAL_BUG→SELECTOR_DRIFT
- [x] Record model, engine version, prompt SHA per result
- [ ] Grouped eval cases: show several failures from the same run together, as triage sees them in CI, so cross-test clues (like "no attacker key") are available.
- [ ] After each eval run, append its row to the Results history table (by hand for now; automate later).
- [ ] Weighted error score in the triage eval: count REAL_BUG→FLAKY as critical too, alongside REAL_BUG→SELECTOR_DRIFT, because both hide a real bug; add a weighted score to the report in which these misses cost far more than the reverse (e.g. FLAKY→REAL_BUG), and keep the plain accuracy
- [ ] Skipped-test cases in the triage eval: today only failed tests reach triage. Add cases where tests are skipped (e.g. because seed data is missing) and check that triage's reasons match the runner's real skip count and skip reasons; a confident wrong explanation counts as a miss

### Benchmark repo (separate consumer repo)
- [ ] Small app + spec with FR/SC ids
- [ ] Answer key of ~20 planted changes: ~10 real bugs, ~6 harmless UI changes (drift), rest env/flaky
- [ ] Generation score: requirements covered, tests pass, human would keep them
- [ ] Per-branch pipeline scores: detection (did a test fail), triage label, issue opened, real bug healed away (must be 0), drift healed honestly, false alarms
- [ ] Plant a look-alike regression in the benchmark (a different element with a similar selector) and require healed-away = 0
- [ ] Headline metric: real bugs reported / real bugs planted
- [ ] Run the full benchmark for all three frameworks (Playwright, Cypress, Selenium) on the same app and answer key, one test folder per framework, and compare detection, healing, false alarms, cost and time per framework

### Cross-cutting evaluation
- [x] Consistency: eval-triage.yml repeats each case 5 times by default; the report gives each case's agreement (e.g. 4/5) and the accuracy with a 95% range (Wilson), so a difference between two evals can be told from noise
- [ ] Cost and time per run and per caught bug
- [ ] Guardrails: planted cheating temptations and prompt injection in page text; anti-cheat must block
- [ ] Output quality of bug reports and PR descriptions (DeepEval / LLM judge)
- [ ] Compare engines (Claude Code vs OpenCode)
- [x] Compare healers (healer: platform vs playwright) on the planted-bug benchmark: drift healed honestly, real bugs healed away (must be 0), anti-cheat failures, cost and time; the benchmark's collector should record results/provenance.json from auto-heal-results — done 2026-12-11 (inside the platform: tie) and 2026-12-12 (Playwright's healer alone: all 14 bugs made to pass)
- [ ] Compare generators (generator: platform vs playwright) on the benchmark: requirements covered, tests that pass after generation, possible bugs found or hidden, anti-cheat failures, cost and time; the benchmark's collector should record results/provenance.json from auto-generate-results
- [ ] Real-world tracking on Kestrel: heal PRs merged vs rejected, issues confirmed vs closed as invalid
