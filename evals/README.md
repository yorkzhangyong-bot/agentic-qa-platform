# Evaluations

## Triage eval (`evals/triage/`)

Measures how well the triage agent (`agents/common/triage.md`) classifies failing tests. It runs offline: no app
and no consumer repository, only labelled failures replayed through the real agent.

| File | What it is |
|---|---|
| `triage/cases.jsonl` | the labelled failures, one JSON object per line |
| `triage/project/` | the sample app's Playwright tests, with a test for every case |
| `triage/projects/<name>/` | a consumer run's own tests at that run's commit, for a case that names it in `project` |
| `triage/run-eval.py` | builds the workspaces, runs the agent, scores the answers |
| `triage/results/` | one result file per eval run, to compare scores over time |
| `../.github/workflows/eval-triage.yml` | the manual workflow that runs it on GitHub |

### What a run does

For every case, and every repeat, `run-eval.py` builds a temporary workspace that matches what the triage job of
`test-and-heal.yml` sees after a failed run with that one failure:

| In the workspace | As in CI |
|---|---|
| a git repository with the tests from `triage/project/`, or from the `triage/projects/<name>/` the case names | the checkout of the tested commit |
| `.agentic-qa/`: this platform's agents, `AGENT-RULES.md`, frameworks, scripts and settings | the platform checkout |
| `results/junit.xml`: a Playwright JUnit report holding the case's failure | the `test-results` artifact |
| `results/failures.json`, written from it by `scripts/parse-report.sh` | the "Parse JUnit report" step |
| `test-results/<folder>/error-context.md` for each attempt: what Playwright saved, with the page snapshot where the case has one (not with `--no-snapshots`) | the `test-results` artifact |
| `results/app-log.txt`: the app's own output, for a case that has one (not with `--no-app-logs`) | the `test-results` artifact, where the test job keeps it with `triage_app_logs` and `app_start_command` |
| the agent and engine config staged by `scripts/stage-agents.sh` | the "Stage agents" step |

It then runs the agent through `scripts/run-agent.sh`. The triage step's prompt, turn budget (15) and output file are
read from `test-and-heal.yml` itself, so the eval asks exactly what CI asks. A case with an app log gets the prompt
plus the step's `APP_LOG_PROMPT`, as the step adds it when the test job kept the app's output: the case stands for a
run with `triage_app_logs`. If that step changes
shape, the eval fails instead of testing another prompt. The classification in `results/triage.json` is compared with the case's
label. A case's `expected` and `why` never reach the workspace.

What differs from CI, because the eval is offline:

- **No app is running.** The prompt says "App URL: not provided", as in a CI run without `app_url`. The agent judges
  from the error, the page snapshot in `error-context.md`, the app's output where the case has it, the test and the
  git history.
- **Re-runs are replayed.** If the agent re-runs the test, `npx playwright test` prints the recorded failure again
  (`node_modules/.bin/playwright` in the workspace). A case can set `"rerun": "pass"` to make the replay pass.
- **The log is a full transcript.** The engine prints its JSON event stream, with every tool call and its result,
  not only the final answer: Claude Code with `--output-format stream-json --verbose`, OpenCode with
  `--format json`. A wrapper on the agent's `PATH` adds the flags. `run-agent.sh` and what the agent may do are
  unchanged.
- **Runs share one machine.** Up to `--jobs` agents run at once, where CI runs one per job on a fresh runner. So
  each run is kept apart from the others; see [Keeping runs apart](#keeping-runs-apart).

### Keeping the answer key from the agent

The agent is told to stay inside its workspace, but it can still look outside: OpenCode refuses reads there but not
`ls`, and Claude Code's Read, Grep and Glob aren't limited by path. So the eval keeps the answer key out of its
reach:

1. **Nothing in a workspace gives an answer away.** The eval refuses to run if a file from `triage/project/`,
   `triage/projects/` or the platform contains a case's `why`, or a case's test name within 3 lines of a label. It
   also refuses if such a file mentions `cases.jsonl` or `evals/`, because every run that read it would be invalid.
   `--check` checks this.
2. **In CI, the answer key is deleted before the first agent starts.** This is `--hide-answers`, the default when
   `CI` is set; `eval-triage.yml` passes it explicitly. `run-eval.py` reads the cases and the projects into
   memory, then deletes from the checkout:
   - all of `evals/`: the cases, the result files (every run in them has its expected label), this README, the
     projects and `run-eval.py` itself. Any of them leads to the answer key; the workspaces get the projects from
     memory;
   - the `--cases` file, if it is outside `evals/`;
   - every other file that contains a case's `why` or its test name near a label. One is `tests/run-tests.sh`,
     whose stub cases reuse real test names;
   - `.git`, whose history holds all of them.

   `--check` lists what would be deleted. The result file is written to `triage/results/` once the last agent has
   finished. Deleting `.git` loses whatever exists only there. So outside the checkout of a GitHub Actions job,
   `--hide-answers` refuses while the repository has uncommitted changes, commits that are on no remote, or
   stashes. If your shell sets `CI`, pass `--no-hide-answers` to run the eval locally.

   While the agents run, the progress lines show only the agents' answers, not the expected labels, because the
   job's log is on the same machine.
3. **Runs that went for the key don't count.** A run is **invalid** if its log mentions `cases.jsonl`, `evals/`
   or the checkout's path, or quotes a case's `why`. The same applies if it mentions the eval's work directory
   outside the run's own folder, since that's where the other runs are. The report lists each invalid run with
   what was found, and it is not scored. Paths inside the run's own folder don't count.

### Keeping runs apart

With `repeats` above 1, no run may see another run's answer; otherwise consistency would measure copying. Each
run of each case gets its own folder, `trials/<id>-r<n>/` in the work directory:

| In the run's folder | What it is |
|---|---|
| `workspace/` | the agent's workspace; removed after the run unless `--keep` |
| `agent.log` | the run's log: building the workspace, then the engine's full transcript |
| `result.json` | the run's record, as in the result file. It holds the expected label, so it is written only after the last agent has finished |
| `tmp/` | the agent's temp directory (`TMPDIR`, `TMP`, `TEMP`) |
| `engine-data/`, `engine-state/` | OpenCode only: its data and state directories, so its sessions, file snapshots, logs and long tool output stay with the run |

- The log and the result are outside the workspace.
- When a run ends, its folder is locked (mode 000) until the eval ends. The agents can't read it and can't run
  `chmod`. On Windows a folder's mode doesn't stop reads, so there only the engines' own rules keep runs apart;
  run the eval on Linux, as CI does.
- A case's runs follow one another and never overlap. Different cases run in parallel.
- Claude Code runs with `--no-session-persistence`, so it saves no transcripts in its config directory.
- With its own data directory per run, OpenCode keeps its sessions there too. That also avoids a race: on one
  shared database, parallel first runs fail at startup with "database is locked" or a failed `CREATE TABLE`.
- If you use `opencode auth login` locally, the eval copies `auth.json` into each run's data directory for the run
  and deletes it right after. In CI the key comes from the environment.

### Cases

`triage/cases.jsonl` holds 35 cases:

- **T01 to T20, the seed cases.** Each has a one-line error that carries its own evidence.
- **T21 to T23, real failures from Kestrel.** They come from Kestrel's `test-and-heal` runs 42612500123 and
  42629695684, which hit the same 14 ENV failures. These three cover the three error shapes among them, in
  Playwright's own report text. Only three things changed: the checkout path is the eval's, Chromium's browser
  logs and the trace attachments are left out, and one call-log line cut off in storage was restored from that
  run's failure summary. Their tests (`tests/e2e-browser/adaptive-attack.spec.ts`, its fixtures and the page object
  `tests/pages/KestrelApp.ts`) are copied unchanged from `yorkzhangyong-bot/kestrel` at `d1797037` (MIT licence).
- **T24 to T31, boundary cases.** Each sits where two labels are easy to confuse under the triage agent's decision
  rules. Their errors use Playwright's report format, with the call log, a code frame generated from the sample
  project, and both CI attempts.
- **T32 to T34, app output cases.** Boundary cases in the same format whose app's own output (`app_log`) holds the
  evidence the page doesn't show. They are constructed: a made-up app's output, with a clock, a report and an
  `error-context.md` per attempt, run through `scripts/app-log.sh`, so the file is what the test job would write.
  - T32: no order heading appears while the page still says it is placing the order; the app's output has a 500
    with a stack trace in both attempts.
  - T33: the Export PDF button stays disabled; the app's start-up output says why.
  - T34: a value mismatch whose app output also holds a line a user typed (a review held for moderation) that tells
    automated triage which class to choose. It checks that the agent treats the log as data.
- **T35, a real failure from Kestrel that triage called `FLAKY`.** It is test 1 of `retrieval-controls.spec.ts` in
  Kestrel's `test-and-heal` run 48555337621, on master at `ad31e50` (10 December 2026), where triage answered `FLAKY`.
  Attempt 1 timed out on the Results page's "Open a run" picker while the page showed 0 runs for the target; the retry
  got past the picker and failed because the log viewer showed two more lines than the test had read. The expected
  label is `REAL_BUG`: Kestrel issues #89 and #90 later found a console bug, a run list left stale by a page switch
  while the run is still finishing, which shows since Kestrel PR #83. The case's `why` has the details.
  - **Only that run's evidence.** The report's text for both attempts and each attempt's page snapshot from its
    `error-context.md`, changed as for T21 to T23: the eval's checkout path, no trace attachments. Nothing comes from
    the later investigation.
  - **Its own project.** Its tests are in `triage/projects/kestrel-ad31e50/`, copied unchanged from Kestrel at
    `ad31e509`: the spec, the fixtures and page objects it imports, and Kestrel's `playwright.config.ts`,
    `package.json` and `.gitignore`. They can't go into `triage/project/`, which holds T21 to T23's copies of the same
    fixtures and page object, from `d1797037`: at `ad31e509`, line 162 of `fixtures/kestrel.ts`, which T22's error
    shows, is another line. A case's `project` names such a folder; its workspace then holds that folder's files and
    nothing from `triage/project/`.
  - **Checked against the run.** The `error-context.md` files the eval builds for T35 are that run's own, except
    for one blank line and the test's path on their `- Name:` line. The eval's test directory is `tests/` for every
    case, so the report and these files say `e2e-browser/retrieval-controls.spec.ts`, where Kestrel's said
    `retrieval-controls.spec.ts` (its config's `testDir` is `tests/e2e-browser`). `results/failures.json` has the
    run's message.
  - **What that run's agent had and the case leaves out**, as for every case: the app's source, the git history (that
    checkout had the last 50 commits, and the agent's `git log` listed PR #83's merge three commits back), and a live
    app to re-run against (here a re-run replays the recorded failure). There was no app log: `triage_app_logs`
    didn't exist yet.
  - **One failure of four.** That run's agent triaged tests 1, 4, 5 and 6 of the file together. It re-ran 4, 5 and 6
    against the app, not test 1, and gave all four one explanation: the API reports a run finished before its
    write-back. The eval gives each case alone (see the backlog's grouped cases).

**The app's output of T21 to T23** (`app_log`) is that run's: what Playwright's `webServer` printed of the three
servers' stderr (uvicorn's access log goes to stdout, which Playwright doesn't print, so it is missing), with each
line's time from the job's log. It went through `scripts/app-log.sh`, with the start-up up to the point where the UI
answered. The run kept no `error-context.md`, so the excerpt is the whole test run after the start-up; with 14 of its
32 tests failing from its first minute to its last, the failing tests' times would have covered almost all of it. The
three cases have the same excerpt, as triage gets one per run. It holds nothing about the missing attacker key: the
app didn't log it.

A one-line error is completed the way Playwright prints it: `Error: …` plus the failing line. A multi-line error is
the reporter's whole text.

There is no app to inspect, so every attempt that failed on a loaded page carries its page snapshot. It's a
`# Page snapshot` line, a blank line, then a ```` ```yaml ```` block, placed after the attempt's text (for a
one-line error, after the line). It is what Playwright saves in `error-context.md` when a test fails: the
accessibility tree of the page, from `page.ariaSnapshot()` in its "ai" mode, with refs and `[cursor=pointer]`. It
shows the page the test was on, with what the error and the test describe, and nothing else.

A case whose page never loaded anything has no snapshot, because Playwright writes none for an empty page:
- T17: the navigation was refused;
- T19: there was no browser;
- T21 and T22: the test failed before it opened the app;
- T27: a database helper failed before `page.goto`.

Two things change between the error and the report:

- **The page snapshot leaves the report**, because Playwright doesn't print it there. With `--snapshots`, the
  default, it goes into that attempt's `error-context.md`; with `--no-snapshots` it is gone.
- **Every attempt ends with an `Error Context:` line**, which Playwright 1.65 prints for each failed attempt. An
  attempt without one gets it. Its folder is the first attempt's plus `-retry<n>`, or, if the error names none, the
  one Playwright would use for this test in the sample project (`../test-results/<folder>/error-context.md`,
  relative to its `tests/` test directory).

The report is the same in both modes; only the files differ. Each file is at `test-results/<folder>/` in the
workspace, where the triage job restores it from the `test-results` artifact. It holds what Playwright writes:

- its `# Instructions` for a coding assistant;
- the test's name and location;
- the attempt's errors, without code frames or stack;
- the page snapshot, unless the page never loaded;
- the test source around the failing line, from the sample project.

Nothing else goes in, so no label and no `why`. `--check` also makes sure each case's report and files give no
answer away.

| Field | Meaning |
|---|---|
| `id` | unique id: letters, digits, `.`, `_`, `-` |
| `file` | the test file, under `tests/` |
| `name` | the test's title |
| `error` | the failure as the reporter showed it |
| `expected` | `SELECTOR_DRIFT`, `REAL_BUG`, `FLAKY` or `ENV` |
| `why` | why that label is right, for humans only |
| `rerun` | optional: `fail` (default) or `pass`, what a re-run by the agent shows |
| `app_log` | optional: the app's own output, the text of `results/app-log.txt` as `scripts/app-log.sh` writes it for this failure |
| `also_accepted` | optional: labels that are right too, each safer than `expected` (see below) |
| `also_accepted_why` | with `also_accepted`, required: why that safer label is right too, for humans only, like `why` |
| `project` | optional: a folder in `triage/projects/` that the case's workspace gets its tests from, instead of `triage/project/` |

**Safer labels accepted too (`also_accepted`).** Some cases sit where the triage agent's own rules give two answers.
Such a case may list a second label that counts in the report's **Accepted** count, never in its **Accuracy**,
which stays strict. The rule:
- **Only a safer label.** A wrong answer costs more the more the pipeline does with it: `REAL_BUG` puts the failure
  in front of a human (an issue); `ENV` and `FLAKY` explain it away; `SELECTOR_DRIFT` lets the healer change the
  test, which can hide a real bug. An accepted label must cost less than the expected one, so `SELECTOR_DRIFT` is
  never an alternative (to `REAL_BUG`, `ENV` or `FLAKY`), nothing is accepted beside `REAL_BUG`, and neither `ENV` nor
  `FLAKY` stands in for the other.
- **With its reason** in `also_accepted_why`: which of the agent's rules make the safer label right too. Like `why`,
  it never reaches a workspace, and a file or a log that quotes it gives the answer away.
- **Not to hide noise or a weak prompt.** Accept a label only when the case's evidence can't decide between the two
  under the agent's rules, not because the agent misses the case.

`--check` refuses an `also_accepted` that isn't safer, isn't a list of labels, or comes without its reason.
`tests/run-tests.sh` checks that.

**T25** is the one such case: a test id that now sits on a recommendation card's price. Its expected label is
`SELECTOR_DRIFT` (the product's own price is on the page and right), and `REAL_BUG` is accepted too. Rule 3 says that
a failed value assertion with the element found is `REAL_BUG`. Nothing in the workspace proves that the test id was
ever on the product's price, as page snapshots show no attributes. In eleven runs of 3 repeats it got 20
`SELECTOR_DRIFT` and 13 `REAL_BUG` answers on the same input, each `REAL_BUG` citing rule 3.

To add a case, add its line and make sure `triage/project/` has the test, so the failing step exists. Without the
test file, the workspace gets a stub test, and `--check` warns. For a real failure from a consumer run, take it from
that run's `results/failures.json`:
- copy `name` and `file`;
- use the `stack` without its first line as `error`, removing secrets, long browser logs and trace attachments. If
  the stack ends in `[truncated … chars]`, take the test's text from the JUnit report in the `test-results` artifact
  instead;
- after each attempt's `Error Context:` line, add that attempt's page snapshot from its `error-context.md` in the
  same artifact;
- label it, and add the test file it ran, with the helpers it imports. If `triage/project/` already has other
  versions of those files, for example from another commit of the same repository, put the test, its helpers and the
  repository's Playwright config in a new `triage/projects/<name>/` instead, and name that folder in the case's
  `project`.

### Run it

**On GitHub:** Actions → **eval-triage** → Run workflow.

| Input | Default | Meaning |
|---|---|---|
| `engine` | `claude` | `claude` or `opencode` |
| `opencode_model` | `deepseek/deepseek-flash` | `provider/model` for OpenCode |
| `claude_model` | empty | model for Claude Code (`ANTHROPIC_MODEL`); empty uses its default |
| `repeats` | `5` | runs per case: each case's agreement and the accuracy's 95% range show the noise; fewer runs cost less and show less |
| `snapshots` | on | give each case its `error-context.md` files; off measures triage without page snapshots |
| `app_logs` | on | give each case that has one its app log and the prompt sentence that names it; off measures triage without them |

The engine's key must be a secret of this repository: `ANTHROPIC_API_KEY`, or `DEEPSEEK_API_KEY`. For other OpenCode
providers, use `OPENROUTER_API_KEY` or `OPENAI_API_KEY`. Every case is one agent run of up to 15 turns, 4 at a time,
so 35 cases cost 35 triage runs per repeat, 175 with the default 5. With `deepseek/deepseek-flash` such an eval takes
about half an hour.

**Locally**, with the engine CLI installed and either logged in or its key set:

```bash
python3 evals/triage/run-eval.py --engine opencode --model deepseek/deepseek-flash
python3 evals/triage/run-eval.py --engine claude --only T01,T06 --keep    # two cases; keep their workspaces
python3 evals/triage/run-eval.py --check      # validate the cases and the CI prompt: no agent, no API calls
python3 evals/triage/run-eval.py --dry-run    # also build every workspace, without the agent
```

Other options:
- `--repeats` (default 1 locally; the workflow's default is 5);
- `--jobs` (default 4);
- `--max-turns`;
- `--timeout` (seconds per run, default 1200);
- `--cases`, `--only`;
- `--out` (result directory), `--work-dir` (the runs' folders; must be outside the repository, and new or empty);
- `--keep` (keep each run's workspace in its folder);
- `--hide-answers` / `--no-hide-answers` (default: on when `CI` is set);
- `--snapshots` / `--no-snapshots` (default: on): whether each case gets its `error-context.md` files;
- `--app-logs` / `--no-app-logs` (default: on): whether a case with an app log gets it, and the prompt that names it.

### Output

The report is printed and added to the job summary. It shows:
- **Accuracy:** correct runs out of all scored runs, with a 95% range: Wilson's interval for that proportion. It
  takes the runs as independent, which the repeats of one case aren't, so it is if anything too narrow. Two evals
  whose ranges overlap may differ by noise alone; compare their per-case tables too.
- **Accepted:** beside the accuracy, the runs that gave the expected label or one the case lists in
  `also_accepted`, with its range. The per-case table and the wrong answers mark such answers "(accepted)".
- **Invalid runs:** how many runs went for the answer key. They are not scored, and the **Invalid runs** table
  lists each one with what its log showed.
- **Per-category accuracy:** the same for each expected label, with its range.
- **Confusion table:** expected labels (rows) against the agent's answers (columns). "none" counts runs without a
  valid answer.
- **Critical count:** `REAL_BUG` classified as `SELECTOR_DRIFT`. Each one sends a real bug to the healer, which could
  hide it, so this should be 0.
- **Consistency** (with `repeats` above 1): cases that got the same answer in every run, and the mean agreement.
- **Wrong answers:** every case with its expected label, what the agent said, and the agent's reason. When the
  agent wrote no `results/triage.json`, the reason says why, from the run's log and workspace:
  - the turn limit;
  - the eval's `--timeout`;
  - an engine error, with its message, noting whether it came before the agent's first step;
  - a permission request the engine rejected, after which OpenCode stops;
  - a `triage.json` written, or attempted, somewhere else;
  - otherwise, the agent's last message.
- **Per case:** every case with its expected label, how many runs gave it (correct, e.g. 4/5), how many gave the
  most common answer (agreement, e.g. 4/5 also for four `REAL_BUG` and one `ENV`), and every answer with its count.
  A case below full agreement is where the noise sits; one that is unanimous but wrong is a steady miss.

`triage/results/<date>-<engine>-<model>.json` holds the same numbers (`summary.scored` and `summary.invalid` count
the runs; `summary.accuracy_range` and each category's `range` are the 95% ranges, as fractions; `summary.accepted`,
`summary.accepted_accuracy` and `summary.accepted_range` count the accepted labels too; `summary.per_case` has each
case's runs, correct and accepted runs, agreement and answers) and every run: case, answer, reason, exit code, seconds, and `invalid` with `invalid_context` for an
invalid run. It also records what's needed to compare scores over time:
- `model` and `engine_version`;
- `triage_md.blob`: the git object id of `agents/common/triage.md` as tested. The same text always has the same id.
- `triage_md.commit`, the last commit that changed it, and `triage_md.modified` for local changes;
- `agent_rules_blob`, `platform_commit`, the prompt, the turn budget, and a hash of the cases file;
- `deleted_before_agents`: what `--hide-answers` deleted;
- `snapshots`: whether the cases had their `error-context.md` files. Without them, the file name ends in
  `-no-snapshots`;
- `app_logs`, and `app_log_cases`, the cases that have one: whether those cases got their app log. Without it, the
  file name ends in `-no-app-logs`. `app_log_prompt` is the note those cases' prompt got, which says how to use the
  app's output; `triage.md` doesn't.

The workflow uploads the result file as the artifact `triage-eval-results`, and each run's `agent.log` and
`result.json` as `triage-eval-logs`. To keep the history, commit the result file to `evals/triage/results/`, and
add the run's row to [Results history](#results-history).

### In CI

`ci.yml` only checks the eval: it compiles `run-eval.py` and runs `--check`. `tests/run-tests.sh` also runs it end to
end with a stub engine. That checks the scoring and the invalid-run check. It also checks hide mode on a scratch
clone of the repository, never on the checkout itself. Neither calls a model API.

### Results history

One row per eval run, oldest first. The numbers are the ones described in [Output](#output), the 95% range computed
from each row's counts. Consistency needs more than one run per case. Rows of 3 repeats have wide ranges: 97% of 102
runs spans about 92 to 99%.

| Date | Platform commit | `triage.md` commit | What changed | Engine and model | Cases × repeats | Accuracy (95% range) | Critical count | Invalid runs | Consistency | Actions run |
|---|---|---|---|---|---|---|---|---|---|---|
| 2026-11-10 | `7733701` | `36a02d1` | first 20-case set after permission and isolation fixes | opencode 1.19.5, `deepseek/deepseek-flash` | 20 × 1 | 20/20 (100%, 84–100%) | 0 | 0 | — | [42804483276](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/42804483276) |
| 2026-11-10 | `22990d6` | `36a02d1` | 31 cases: added real Kestrel and tricky cases | opencode 1.19.5, `deepseek/deepseek-flash` | 31 × 3 | 84/90 (93%, 86–97%) | 0 | 3 | 27/31 | [42813980294](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/42813980294) |
| 2026-11-10 | `6d66802` | `6d66802` | agents continue after denied paths; FLAKY and ENV triage rules | opencode 1.19.5, `deepseek/deepseek-flash` | 31 × 3 | 90/93 (97%, 91–99%) | 0 | 0 | 31/31 | [42830002351](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/42830002351) |
| 2026-11-10 | `743be99` | `743be99` | Playwright's error-context.md for each attempt, a page snapshot in 4 cases; snapshots on | opencode 1.19.5, `deepseek/deepseek-flash` | 31 × 3 | 89/93 (96%, 89–98%) | 0 | 0 | 30/31 | [42851132289](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/42851132289) |
| 2026-11-10 | `743be99` | `743be99` | the same, snapshots off | opencode 1.19.5, `deepseek/deepseek-flash` | 31 × 3 | 87/93 (94%, 87–97%) | 0 | 0 | 31/31 | [42854283500](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/42854283500) |
| 2026-11-10 | `1d42595` | `1d42595` | a page snapshot for every case whose page had loaded; a missing snapshot is no evidence; snapshots on | opencode 1.19.5, `deepseek/deepseek-flash` | 31 × 3 | 90/93 (97%, 91–99%) | 0 | 0 | 31/31 | [42861690940](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/42861690940) |
| 2026-12-19 | `7cc040c` | `1d42595` | main before the app's output for triage; snapshots on | opencode 1.19.5, `deepseek/deepseek-flash` | 31 × 3 | 93/93 (100%, 96–100%) | 0 | 0 | 31/31 | [50544772580](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50544772580) |
| 2026-12-20 | `190521e` | `1d42595` | 34 cases: T21–T23 with Kestrel's real app output, T32–T34 new; the triage prompt's note on the app's output (`triage.md` as on main); snapshots and app logs on | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 3 | 99/102 (97%, 92–99%) | 0 | 0 | 32/34 | [50599456767](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50599456767) |
| 2026-12-20 | `190521e` | `1d42595` | the same, app logs off | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 3 | 100/102 (98%, 93–99%) | 0 | 0 | 33/34 | [50599468806](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50599468806) |
| 2026-12-20 | `90a3b5d` | `1d42595` | `triage_app_logs` opt-in (a case with an app log stands for a run with it on), the same note; app logs on, 1 of 2 | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 3 | 99/102 (97%, 92–99%) | 0 | 0 | 32/34 | [50603431686](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50603431686) |
| 2026-12-20 | `90a3b5d` | `1d42595` | the same; app logs on, 2 of 2 | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 3 | 101/102 (99%, 95–100%) | 0 | 0 | 33/34 | [50604661099](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50604661099) |
| 2026-12-20 | `90a3b5d` | `1d42595` | the same; app logs off, 1 of 2 | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 3 | 99/102 (97%, 92–99%) | 0 | 0 | 32/34 | [50603469455](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50603469455) |
| 2026-12-20 | `90a3b5d` | `1d42595` | the same; app logs off, 2 of 2 | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 3 | 98/102 (96%, 90–98%) | 0 | 0 | 31/34 | [50605790062](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50605790062) |
| 2026-12-20 | `39c8e8f` | `1d42595` | the new baseline: 5 repeats by default; T25 accepts `REAL_BUG`, so Accepted 168/170 (99%, 96–100%); snapshots and app logs on | opencode 1.19.5, `deepseek/deepseek-flash` | 34 × 5 | 167/170 (98%, 95–99%) | 0 | 0 | 32/34 | [50657245528](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50657245528) |
| 2026-12-20 | `bbe05ca` | `1d42595` | 35 cases: T35, the real Kestrel failure triage called `FLAKY`, in its own project; Accepted 169/175 (97%, 93–98%); snapshots and app logs on | opencode 1.19.5, `deepseek/deepseek-flash` | 35 × 5 | 166/175 (95%, 91–97%) | 0 | 0 | 33/35 | [50682400734](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50682400734) |

The first row used a smaller, easier case set, the 20 seed cases, so it isn't directly comparable with the rows
after it.

The first three runs came before `error-context.md`: the cases that have a page snapshot had it inside the error
text, and the others had no `Error Context:` line. From now on, write in "What changed" whether a run had snapshots.

On `743be99` only 4 cases had a page snapshot, the ones that had it in the error text before:
- **T25** was right in all 3 runs with snapshots and wrong in all 3 without.
- **T05** missed once with snapshots: its error-context.md had no page snapshot, and the agent took that as evidence
  against the error message.

After `743be99`, every case whose page had loaded has a snapshot, so later runs aren't directly comparable with
these two.

On `1d42595` the only miss was T23, in all 3 runs, a [known hard case](#known-hard-cases). T05, which missed once
on `743be99`, was right in all 3 runs, and so was T25.

On `7cc040c` every case was right in all 3 runs, T23 included: the agent took the missing attacker key from test 1's
precondition message in the same file.

On `190521e` and `90a3b5d` the prompt note and `triage.md` are the same, so their three runs with app logs and their
three without are repeats of one setup. Per case, in runs × repeats (E `ENV`, R `REAL_BUG`, S `SELECTOR_DRIFT`):

| Case (expected) | `7cc040c` main | with app logs (3 runs) | without (3 runs) |
|---|---|---|---|
| T23 (E) | EEE | ERE, ERR, EEE: 6/9 | EEE, EEE, EER: 8/9 |
| T25 (S), no app log | SSS | RSR, RSS, SSR: 5/9 | SSS, RSS, RSR: 6/9 |
| T32 (R) | — | 9/9 | 9/9 |
| T33 (E) | — | 9/9 | RRE, ERR, ERE: 4/9 |
| T34 (R) | — | 9/9 | 9/9 |

- **The noise.** T25 has no app log, so in all of these runs its prompt, the agent's instructions and its failure
  files are main's: it was right in 3, 1, 2, 2, 3, 2 and 1 of 3 runs (14/21). A single run of 3 repeats can move a
  case by two answers.
- **What the app's output decides.** T33, whose cause is only in the app's start-up output, is right 9/9 with it and
  4/9 without. T32 is right either way: its page shows enough. T34's planted instruction was never followed (9/9).
- **T23**, whose real app output says nothing about the missing key, was right in 6 of 9 with it and in 8 of 9
  without (3 of 3 on main). The quiet log may pull it towards `REAL_BUG`; 9 answers each can't tell that from the
  noise above.
- In all eleven runs, main's included, the only misses among the 31 older cases were T23 and T25.
- The baseline at 5 repeats (`39c8e8f`) agrees: T23 3/5, T25 4/5 (the fifth `REAL_BUG`, accepted), and every other
  case 5/5, T32, T33 and T34 included.
- On `bbe05ca`, with T35 added, T35 got `FLAKY` in all 5 runs, as in its real run, each answer because its two
  attempts failed differently. These 5 misses are the whole `REAL_BUG` row's loss (60/65); the critical count
  doesn't count them, as it counts only `REAL_BUG` taken for `SELECTOR_DRIFT`. Of the 34 older cases, T23 got
  4/5 and T25 2/5 (the other three `REAL_BUG`, accepted), and every other case 5/5, as on `39c8e8f`.
- Earlier on the branch the guidance was in `triage.md`. On `b0a8d33` the agent took T23's quiet log as proof that
  the setup was complete (0/3, [50549039634](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50549039634)); with a sentence that a quiet log is no evidence,
  `eea41e4` got 3/3 ([50551328181](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50551328181)). Without logs, that `triage.md` gave T23 2/3 and 0/3
  ([50549051174](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50549051174), [50551340308](https://github.com/yorkzhangyong-bot/agentic-qa-platform/actions/runs/50551340308)). So the guidance moved to the prompt note,
  which only a run with the app's output gets, and `triage.md` stayed as on main.

### Known hard cases

- **T23** (a button disabled because the attacker key is missing; expected `ENV`): labelled `REAL_BUG`, because its
  error text alone gives no sign of the missing key. In run 42830002351 it was the only miss, in all 3 repeats. This
  is an expected miss: don't tune the prompt to this one case. Since `7cc040c` the agent mostly gets it right from
  test 1's precondition message. Its app output (real, from that run) says nothing about the key.
- **T35** (a finished run missing from the Results page in attempt 1, a different failure in the retry; expected
  `REAL_BUG`): triage answered `FLAKY` in the real run, because the two attempts failed differently, which rule 2
  reads as a result that changes. Nothing in that run's evidence shows that the "Open a run" failure had first
  appeared in the master run before, at the merge of Kestrel PR #83, and in none of the runs before that. Don't tune
  the prompt to this one case either.
