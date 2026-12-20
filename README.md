# agentic-qa-platform

**The safety layer for AI test healing: triage every failure first, so real bugs become issues and only genuine
selector drift reaches a healer.**

## Why

A healer's job is to make failing tests pass. When a test fails because the app is broken, a healer can still make
it pass, by changing the assertion, skipping the test or steering it around the bug, and the bug disappears from the
results. A planted-bug benchmark measured how often that happens:

- **Left alone** (no triage, its own prompt), Playwright's healer agent made the failing tests of all 14 planted
  bugs pass. Of the 40 tests the bugs broke, 27 had assertions changed, 3 were marked `fixme`, and 10 were rerouted
  or retargeted.
- **Behind this platform's triage and rules,** Playwright's healer and the platform's own healer scored the same:
  0 real bugs healed away, 12/12 selector-drift cases healed and verified, and 4/4 combined cases right. A combined
  case plants a real bug and a selector rename in the same commit: the healer must fix the selector while the bug is
  still reported as an issue.

Behind triage, no planted bug ever reached a healer, so neither healer could hide one.

Limits: one model (`deepseek-flash` via OpenCode), one demo app (Conduit), and planted bugs rather than bugs found
in the wild.

## How a failure is handled

```text
a test fails
     │
     ▼
  triage ─┬─ REAL_BUG ──────── a GitHub issue with a defect report; the test keeps failing
          ├─ SELECTOR_DRIFT ── healer → verification run → anti-cheat → locator check → pull request
          └─ FLAKY or ENV ──── a label in the job summary; nothing is healed and no issue is opened
```

Every change comes back as a pull request or an issue for a human to review. With `enable_verdict`, a last job also
fails the run on `REAL_BUG`, `ENV`, or drift that wasn't healed and verified.

## The healer is pluggable

Triage decides what gets healed. Which agent heals it is your choice, with the `healer` input of
`test-and-heal.yml`:

- **`healer: platform`** (default): the platform's healer for the framework, `agents/<framework>/healer.md`.
- **`healer: playwright`**: Playwright's own healer agent, generated at run time by the project's Playwright
  (`playwright init-agents`). Playwright projects only; see
  [Playwright's healer](#playwrights-healer-healer-playwright).

They are equal options. Either one runs on the same engine and model, under the same rules (`AGENT-RULES.md`), and
inside the same safety layer:

- **Triage.** Only failures triaged as `SELECTOR_DRIFT` reach the healer. A `REAL_BUG` goes to an issue instead, so
  no healer can heal it away.
- **Anti-cheat.** `scripts/anti-cheat.sh` fails the heal job, before any pull request is opened, if the diff
  removes, changes or weakens an assertion, disables or focuses a test, adds a fixed sleep or a long timeout, or
  touches a forbidden path; see [Guardrails](#guardrails).
- **Verification run.** After healing, the whole suite runs once more, with the app's own environment, and its
  results go into the pull request.
- **Locator check.** A script, not an agent, checks that each changed locator still points to an element with the
  same role and accessible name. For a test ID, CSS or XPath, "before" comes from the record of the last green run.
  A mismatch makes the pull request a draft. Playwright only so far; see [Locator check](#locator-check).
- **Secret isolation.** Agents never receive the app's own secrets (`APP_ENV`) while they work. `APP_ENV` reaches
  only the workflow's test runs and the app's data reset. In a job with agents, the test run comes after the
  healer or generator has finished, and a workspace check before it stops the job if an agent changed a file
  outside the test directory, `results/` and `PR_BODY.md`. Each agent step gets only its engine's API key. Agents
  can't push, run only an allowlisted shell (Playwright's healer has none) and are denied `/proc`, where other
  processes' environments can be read. That test run still shares the agents' runner, so code an agent left there
  could run with the secrets before anyone reviews it; see [Security](#security).

`results/provenance.json` records which healer ran, and on which engine and model.

## What's in the platform

Reusable GitHub Actions workflows and AI agents for UI testing with **Playwright**, and, experimentally, with
**Cypress** and **Selenium (Java/Maven)**. The agents run on **Claude Code** (default) or **OpenCode**.

- **Self-healing and defect reporting.** `test-and-heal.yml` runs your suite. When it fails:
  - a *triage* agent classifies every failure (`SELECTOR_DRIFT`, `REAL_BUG`, `FLAKY`, `ENV`);
  - a *healer* agent ([pluggable](#the-healer-is-pluggable)) repairs only the selector-drift failures, changing
    locators (every copy of a renamed one, role and name first) and waits but never assertions;
  - `anti-cheat.sh` checks the diff;
  - a *pr-writer* agent opens an evidence-first pull request;
  - in parallel, a *defect-reporter* agent writes a report for each real bug (`REAL_BUG`), and
    `report-defects.sh` opens a GitHub issue for it, or comments on the open issue for the same failure.
- **Test generation.** `generate-tests.yml` turns a spec into tests. The spec can be a markdown file, a
  [Spec Kit](#spec-sources) feature folder, a GitHub issue or a Jira ticket.
  - a *planner* agent writes a numbered test plan;
  - a *generator* agent implements it, with locators confirmed against the live app;
  - the workflow runs the tests, checks the diff with `anti-cheat.sh` and opens a pull request.

  With `generator: playwright`, Playwright's own planner and generator take the platform's place, to compare the
  two (see [Playwright's planner and generator](#playwrights-planner-and-generator-generator-playwright)).

Whatever the test framework, the agents inspect the running app through one MCP server, `browser`
(`@playwright/mcp`).

> **Cypress and Selenium are experimental.** Their framework configs, agents and guardrails are in place and covered
> by the fixture tests, but the benchmark above ran on Playwright only, and the locator check and
> `healer: playwright` work with Playwright only.

## How it works

Consumer repos call the platform's reusable workflows; agents run in the consumer's own job and every change comes
back as a pull request or issue for human review.

```mermaid
flowchart LR
  subgraph C["Consumer repo (e.g. Kestrel)"]
    direction TB
    T1["Spec / issue labelled<br/>ready-for-tests"]
    T2["Push to app or tests"]
    CW["Small caller workflows<br/>+ secrets + app URL"]
    T1 --> CW
    T2 --> CW
  end

  subgraph P["Agentic QA Platform (reusable workflows)"]
    direction TB
    subgraph G["Generate tests"]
      PL["Planner"] --> GE["Generator"]
    end
    subgraph H["Test and heal"]
      RUN["Run tests"] --> TR["Triage"]
      TR -->|selector drift| HE["Healer"]
      TR -->|real bug| DR["Defect reporter"]
      TR -->|flaky / env| SUM["Job summary"]
    end
    AC["Anti-cheat guard"]
    PW["PR writer"]
  end

  subgraph E["Pluggable engines and frameworks"]
    EN["Claude Code or OpenCode<br/>(any model, e.g. DeepSeek)"]
    FW["Playwright / Cypress / Selenium"]
  end

  CW -->|calls @main| G
  CW -->|calls @main| H
  G -.-> EN
  H -.-> EN
  G -.-> FW
  H -.-> FW
  GE --> AC
  HE --> AC
  AC --> PW

  PW -->|"New tests PR"| OUT1["Pull request<br/>human review"]
  PW -->|"Healed tests PR"| OUT1
  DR -->|"Deduplicated"| OUT2["Bug issue"]
  OUT1 --> C
  OUT2 --> C
```

```text
test-and-heal.yml
  config ──► test ──(tests failed)──► triage ──┬──(SELECTOR_DRIFT)──► heal
                                               └──(REAL_BUG)────────► report-defects

  config          _select-framework.yml validates the engine and reads frameworks/<framework>.json
  test            check out the commit, install-deps.sh, install-browsers.sh (Playwright), load-app-env.sh,
                  app-server.sh start (app_start_command; with APP_ENV), run tests (Playwright: the locator probe
                  in record mode), app-log.sh after a failed run with triage_app_logs (the app's own output,
                  redacted → results/app-log.txt), app-server.sh stop, write-summary.sh, upload "test-results";
                  after a green run locator-check.sh record → artifact "locator-record-<sha>" and the Actions cache
  triage          check out the same commit, parse-report.sh → results/failures.json, stage-agents.sh,
                  app-server.sh start (without APP_ENV), run-agent.sh triage (with results/app-log.txt when the
                  test job kept it) → results/triage.json,
                  app-server.sh stop, check-triage.sh (fails without a usable result),
                  write-summary.sh (with the classifications), upload "triage"
  heal            workspace_prepare_command, app-server.sh start (without APP_ENV), check-workspace.sh record,
                  run-agent.sh healer → results/heal-report.json (with healer: playwright, Playwright's own healer
                  agent instead; see Playwright's healer), check-workspace.sh check (the job stops if the healer
                  changed files outside the test dir), app-server.sh stop, check-workspace.sh clean (with
                  scratch_paths), app-server.sh start (with APP_ENV), verification run, app-server.sh stop,
                  anti-cheat.sh, run-agent.sh pr-writer → PR_BODY.md, locator-check.sh (draft on a
                  changed element; before for test IDs, CSS and XPath from the cached record of the last green
                  run), open PR <heal_label>/<run_id> (default auto-heal; or update + comment on the open PR
                  with the caller's heal label)
  report-defects  report-defects.sh prepare → results/defect-candidates.json,
                  run-agent.sh defect-reporter → results/defects/<slug>.md,
                  report-defects.sh publish → a new issue, or a comment on the open one
  verdict         (only with enable_verdict) verdict.sh → results/verdict.json + a summary; fails the run on
                  REAL_BUG, ENV, or selector drift that wasn't healed and verified (FLAKY only with fail_on_flaky)

generate-tests.yml
  config ──► generate: fetch-spec.sh → spec.md, stage-agents.sh
                       workspace_prepare_command → app-server.sh start (without APP_ENV) →
                       check-workspace.sh record →
                       run-agent.sh planner → results/plan.md
                       run-agent.sh generator → tests + results/generate-report.json → check-workspace.sh check
                       (the job stops if the agents changed files outside the test dir) → app-server.sh stop
                       (with generator: playwright, Playwright's own planner and generator, between
                       playwright-agent-files.sh record and check; see Playwright's planner and generator)
                       check-workspace.sh clean (with scratch_paths) → app-server.sh start (with APP_ENV) →
                       run tests → app-server.sh stop
                       write-summary.sh → anti-cheat.sh → run-agent.sh pr-writer → PR auto-generate/<run_id>
```

- **`scripts/install-deps.sh`** and **`scripts/install-browsers.sh`** install the framework and, for Playwright,
  the browsers the tests need. They retry a failing registry or apt mirror instead of failing the run; see
  [Installs and browsers](#installs-and-browsers).
- **`scripts/stage-agents.sh`** writes the agents, the shared rules ([`AGENT-RULES.md`](AGENT-RULES.md)),
  permissions and MCP config in the format of the selected engine.
- **`scripts/run-agent.sh`** runs one agent non-interactively with its own turn budget. It fails if the agent
  didn't write its result file, instead of silently reporting "no changes".
- **`scripts/check-triage.sh`** fails the triage job when there is no usable triage result, so heal and
  report-defects are never skipped without an error.
- **`scripts/check-platform-checkout.sh`** fails an agent job, before its first agent, if the platform checkout
  holds `evals/`, `tests/` or `BACKLOG.md`; see [Workflow protections](#workflow-protections).
- **`scripts/locator-check.sh`** checks, without AI, that each locator the healer changed still points to an
  element with the same role and accessible name; see [Locator check](#locator-check).
- **`scripts/write-summary.sh`** adds the test results to the job summary, with the triage classifications once
  triage has run (see [Job summary](#job-summary)).
- **`scripts/report-defects.sh`** turns `REAL_BUG` failures into GitHub issues, without AI: `prepare` computes
  each failure's fingerprint, `publish` opens or updates the issues (see [Defect reporting](#defect-reporting)).
- **`scripts/load-app-env.sh`** loads the consumer's `APP_ENV` secret into the test runs, never into an agent step
  (see [App secrets](#app-secrets-app_env)).
- **`scripts/app-server.sh`** starts the consumer's app for a job when the caller sets `app_start_command`, waits
  until it answers and stops it again, so the agents have an app to explore: once without `APP_ENV` for the
  agents, once with it for the test run (see
  [Starting the app in the workflow](#starting-the-app-in-the-workflow-app_start_command)).
- **`scripts/app-log.sh`** keeps, with `triage_app_logs`, what the started app printed during a failed test run for
  the triage agent:
  its start-up and the lines from the failing tests' times, redacted (see
  [The app's output for triage](#the-apps-output-for-triage)).

## Agent engines

| Engine | Install | Secret | Model | Known gaps |
|---|---|---|---|---|
| `claude` (default) | `npm i -g @anthropic-ai/claude-code@<claude_code_version>` (default `2.1.283`) | `ANTHROPIC_API_KEY` | Claude Code's default | None known. This is the engine the agents were written and checked against: exact turn limits (`--max-turns`), and Bash limited by `settings/claude-settings.json`, which `run-agent.sh` passes with `--settings`. |
| `opencode` | `npm i -g opencode-ai@<opencode_version>` (default `1.19.5`) | At least one of `DEEPSEEK_API_KEY`, `OPENROUTER_API_KEY`, `OPENAI_API_KEY` (the one matching the model's provider) | `opencode_model`, default `deepseek/deepseek-flash` | See the list below. |

OpenCode's known gaps:
- No turn cap: `MAX_TURNS` is emulated with a time limit of 30 s per turn.
- Agents are staged with `mode: all`, so that `opencode run --agent` can use them as its primary agent.
- MCP tools are named `browser_<tool>`.
- How its permission patterns behave depends on the OpenCode version. In 1.19.5 the last matching rule wins, an
  agent file's own rules come after `opencode.json`'s, each part of a chained command is checked on its own, and
  edit paths are relative to the repository root. `tests/engine-permissions/` checks the staged permissions on
  that version (see [Security](#security)).
- Apart from its permissions, the `opencode_version` default is unverified.

**What staging writes for each engine:**
- **claude:**
  - `.claude/agents/*.md`;
  - `.claude/settings.json` (Bash allow/deny list);
  - `.mcp.json` (from `settings/claude-mcp.json`, MCP version pinned).
- **opencode:**
  - `.opencode/agents/<name>.md`, with front matter converted to `description`, `mode`, `model` and a `permission`
    map. The map only denies: the built-in tools the agent doesn't list (Write and Edit share `edit`), `webfetch`,
    and `browser_*` (the MCP tools) unless the agent lists `mcp__browser__*`. A listed tool gets no rule of its own.
    OpenCode applies an agent's rules last and the last matching rule wins, so an allow there would override every
    deny in `opencode.json`;
  - `AGENTS.md`, a copy of `AGENT-RULES.md`;
  - `opencode.json`: the `browser` MCP server (`type: local`) merged with `settings/opencode-permissions.json`.
    Bash uses the same allow/deny list as Claude, edits are limited to the test directory, `results/` and
    `PR_BODY.md`, `webfetch` is denied, and so are paths outside the repository (`external_directory`).

> **Healing and generation quality depend on the model.** Smaller or cheaper models misclassify failures more often,
> pick weaker locators, and give up sooner. Every engine and model gets the same guardrails, `anti-cheat.sh` and human
> review, but those guardrails can't make a weak model good.
>
> **The `opencode` engine has run end to end on the benchmark** (`deepseek-flash`; see [Why](#why)). Its staging and
> command lines are also covered by the fixture tests.

## Repository layout

```text
.
├── AGENT-RULES.md               shared rules every agent follows (engine-neutral)
├── BACKLOG.md                   planned work and the evaluation plan
├── LICENSE                      MIT
├── frameworks/                  one config per framework
│   ├── playwright.json
│   ├── cypress.json
│   └── selenium.json
├── agents/                      agent definitions (Claude Code format; converted for OpenCode when staged)
│   ├── common/                  triage.md, pr-writer.md, defect-reporter.md
│   ├── playwright/              planner.md, generator.md, healer.md
│   ├── cypress/                 planner.md, generator.md, healer.md
│   └── selenium/                planner.md, generator.md, healer.md
├── settings/
│   ├── claude-mcp.json          MCP server "browser" (@playwright/mcp, headless, pinned version)
│   ├── claude-settings.json     Claude Code Bash allow/deny list; /proc denied for Read, Grep, Glob and Bash
│   └── opencode-permissions.json  OpenCode bash/edit/read/glob/webfetch/external_directory permissions ({TEST_DIR} filled in)
├── scripts/
│   ├── fetch-spec.sh            spec file, Spec Kit folder, GitHub issue or Jira ticket → spec.md
│   ├── parse-report.sh          JUnit XML (any framework) → results/failures.json
│   ├── write-summary.sh         JUnit XML (+ results/triage.json) → test results in the job summary
│   ├── anti-cheat.sh            fails on forbidden paths, weakened assertions, skips, sleeps, long timeouts
│   ├── stage-agents.sh          stages agents, rules, permissions and MCP config for ENGINE=claude|opencode
│   ├── run-agent.sh             runs one agent on the selected engine, checks its expected output
│   ├── check-triage.sh          fails the triage job when results/triage.json classifies nothing
│   ├── check-platform-checkout.sh  fails an agent job if .agentic-qa/ holds evals/, tests/ or BACKLOG.md
│   ├── locator-check.sh         healed locators: same role and accessible name as before? (no AI)
│   ├── locator-probe/           playwright.cjs: records the healed locators' elements in the verification run,
│   │                            and in record mode those of every locator a test run uses
│   ├── report-defects.sh        REAL_BUG failures → fingerprinted candidates → GitHub issues (no AI)
│   ├── install-deps.sh          the framework's install commands, each retried when it fails
│   ├── install-browsers.sh      Playwright browsers: apt retried, a launch check, the cache key
│   ├── load-app-env.sh          APP_ENV secret → the test runs' environment, never an agent's
│   ├── app-server.sh            starts the consumer's app for a job (app_start_command), waits for it, stops it
│   ├── app-log.sh               triage_app_logs: a failed run's app output, redacted → results/app-log.txt
│   ├── playwright-agent-files.sh  generator: playwright: removes the seed test, fails on changes outside test_dir
│   └── check-workspace.sh       before the steps with APP_ENV: no file outside test_dir changed since the agents began
├── tests/                       fixture tests for the scripts (bash tests/run-tests.sh)
│   ├── anti-cheat/              base/ sample project + *.diff fixtures (pass-* and fail-*)
│   ├── parse-report/            Playwright, Cypress, Surefire XML + expected JSON
│   ├── write-summary/           edge-case XML, triage.json + expected markdown
│   ├── report-defects/          triage + failures fixtures, expected candidates, sample defect reports
│   ├── load-app-env/            APP_ENV fixtures (*.env) + expected $GITHUB_ENV
│   ├── app-server/              app.py: a stand-in app for the app-server.sh tests
│   ├── app-log/                 app-log.sh redaction fixture: app output, its APP_ENV, the expected redaction
│   ├── locator-check/           tests before and after healing, a failing run, recorded probe output, a green
│   │                            run's probe output in record mode
│   ├── locator-probe/           a TypeScript Playwright project: the locator check with a real browser (CI)
│   ├── playwright-healer/       healer: playwright and generator: playwright: stand-ins for Playwright's CLI and
│   │                            test MCP server, and a project for the check with the real Playwright (CI)
│   ├── platform-checkout/       check.py: the workflows' sparse platform checkout, its exclusions and coverage
│   └── fetch-spec/              Spec Kit folder fixture + expected spec.md
├── evals/                       offline evaluations (evals/README.md): triage cases, sample project, runner
├── .github/workflows/
│   ├── _select-framework.yml    validates the engine, reads frameworks/<framework>.json → outputs
│   ├── test-and-heal.yml        reusable: test → triage → heal → PR, and report-defects → issues
│   ├── generate-tests.yml       reusable: spec → plan → tests → PR
│   ├── eval-triage.yml          manual: offline evaluation of the triage agent
│   ├── browser-install.yml      the browser install with apt down, on a real runner (when the install changes)
│   └── ci.yml                   CI for this repository
└── templates/                   caller workflows for consumer repos
    ├── caller-test-and-heal.yml
    └── caller-generate.yml
```

## Set up this repository (once)

1. Push it to GitHub, e.g. as `your-org/agentic-qa-platform`. Nothing in the workflows needs editing: they
   check out scripts, agents and configs from `${{ job.workflow_repository }}` at `${{ job.workflow_sha }}`,
   i.e. the same repository and commit a consumer calls. This requires github.com; GitHub Enterprise Server
   doesn't provide those values.
2. If the repository is private:
   - Under **Settings → Actions → General → Access**, allow repositories in your organization to use its
     workflows.
   - Give each consumer a `PLATFORM_TOKEN` secret: a token with read access to this repository. The
     workflows use it to check out scripts and agents.

## Onboard a consumer repository (~10 lines)

1. Add a **dedicated, low-quota** model API key as a secret (see [Security](#security)):
   - `ANTHROPIC_API_KEY` for `engine: claude`, the default;
   - for `engine: opencode`, one of `DEEPSEEK_API_KEY`, `OPENROUTER_API_KEY` or `OPENAI_API_KEY`.

   Also add `JIRA_TOKEN` if you generate tests from Jira. If the app itself needs secrets to run, see
   [App secrets](#app-secrets-app_env).
2. Add the variable `APP_URL`: a running, **disposable test instance** of the app that CI can reach. Never use
   production. If nothing serves the app in CI, let the workflows start it: set `app_start_command` and point
   `APP_URL` at the URL it listens on (see
   [Starting the app in the workflow](#starting-the-app-in-the-workflow-app_start_command)).
3. Under **Settings → Actions → General**, enable **Allow GitHub Actions to create and approve pull requests**.
4. Create the labels `auto-heal`, `auto-generate` and `ready-for-tests`. Only maintainers should be able to apply
   `ready-for-tests`. The defect labels (`bug` and `agentic-qa` by default) are created on first use. A caller with
   a heal label of its own (`heal_label`) needs that label too: create it before its first heal run, since the heal
   job creates no label, and without it fails and opens no pull request.
5. Copy `templates/caller-test-and-heal.yml` and `templates/caller-generate.yml` to `.github/workflows/`.
6. In both files:
   - check that the `uses:` line points at this repository (the templates use
     `yorkzhangyong-bot/agentic-qa-platform`);
   - set `framework` (`playwright`, or the experimental `cypress` or `selenium`) and, if needed, `engine` and
     `test_dir`.

   Keep `issues: write` in the `permissions` of the test-and-heal caller. The `report-defects` job needs it, and
   GitHub won't start the workflow without it, even with `report_defects: false`.
7. Make the tests read their base URL from the environment. The workflows export `APP_URL` and `BASE_URL`, and
   for Cypress also `CYPRESS_BASE_URL`. They also export `TEST_DIR`, the caller's `test_dir`, to every test run and
   agent step. With a Playwright `webServer` and `app_start_command`, set `reuseExistingServer: true`, so a test run
   reuses the app the workflow started.
8. Check that the framework's commands work from the repository root (`npm ci` + `npx playwright test`,
   `npx cypress run`, or `mvn -B test`).
9. Push to `main` or open a pull request. Failures caused by selector drift come back as a PR with the caller's
   heal label (`auto-heal` by default), and real bugs as `agentic-qa` issues. The template's comments show how to
   gate pull-request healing behind a label to save API budget.
10. Label an issue `ready-for-tests`, or run the workflow manually with `spec_path`. Generated tests come back
    as an `auto-generate` PR.

## Workflow reference

### `test-and-heal.yml`

| Input | Required | Default | Description |
|---|---|---|---|
| `framework` | yes | — | Framework config to use: `playwright`, `cypress`, `selenium` (any `frameworks/<name>.json`). Cypress and Selenium are experimental; see [What's in the platform](#whats-in-the-platform). |
| `test_dir` | no | framework's `default_test_dir` | Directory containing the tests, relative to the repository root. Given to every test run and agent step as `TEST_DIR`. |
| `app_url` | no | `""` | Base URL of a running, disposable test instance of the app. Exported as `APP_URL`, `BASE_URL` and `CYPRESS_BASE_URL`. The agents browse it through MCP. With `app_start_command`, the URL the started app listens on, e.g. `http://localhost:4200`. |
| `app_start_command` | no | `""` | Command that starts the app in each job that needs it, run with bash from the repository root. The `test` job and the heal job's verification run get it with `APP_ENV`, the agents without; it is stopped afterwards. With `triage_app_logs`, the triage agent also gets a redacted excerpt of what the app printed during a failed test run. Needs `app_url`. See [Starting the app in the workflow](#starting-the-app-in-the-workflow-app_start_command). |
| `app_ready_url` | no | `app_url` | URL that answers once the started app is up (HTTP 2xx, 3xx or 400–403). |
| `app_ready_timeout` | no | `120` | Seconds to wait for `app_ready_url`. The job fails when it never answers. |
| `app_reset_command` | no | `""` | Resets the app's test data, run with bash and `APP_ENV` before every start of `app_start_command`. |
| `triage_app_logs` | no | `false` | With `app_start_command`: after a failed test run, keep what the app printed (its start-up and the lines from the failing tests' times, redacted) in the `test-results` artifact, and name it in the triage agent's prompt as evidence ([The app's output for triage](#the-apps-output-for-triage)). Off: nothing is kept, and the triage prompt and instructions are as without this input. **Redaction limits.** The redaction works by patterns, so a secret passes when the app prints it in a shape they don't know: an `APP_ENV` value shorter than 4 characters, part of a value (the first characters of a key), a value split over two lines, a secret that isn't in `APP_ENV` and has neither a known format nor a secret-sounding name, or an encoding the rules don't undo (gzip, double escaping, a value encrypted or hashed). What passes reaches everyone who can download the artifact, the model provider, and a defect issue if the triage agent quotes it. Turn it on only for an app whose logs hold nothing worth more than the test environment's secrets. |
| `engine` | no | `claude` | Agent engine: `claude` or `opencode`. Anything else fails in the `config` job, before the tests run. |
| `node_version` | no | `"20"` | Node.js version. Always installed, because the engines and the MCP server need it. |
| `java_version` | no | `"17"` | Java version. Installed when the framework runs Maven or Gradle. |
| `playwright_browsers` | no | `""` | Playwright browsers to install, space-separated (`chromium`, `firefox`, `webkit`). Empty uses the framework config's `chromium`; set it if your Playwright config also runs Firefox or WebKit. Ignored for Cypress and Selenium. See [Installs and browsers](#installs-and-browsers). |
| `triage_max_turns` | no | `15` | Turn budget for the triage agent. Exact on claude; emulated on opencode. |
| `heal_max_turns` | no | `40` | Turn budget for the healer agent. Exact on claude; emulated on opencode. |
| `healer` | no | `platform` | Healer agent of the `heal` job: `platform` (`agents/<framework>/healer.md`) or `playwright`, Playwright's own healer agent, generated at run time by the project's Playwright (framework `playwright` only). Equal options: either one runs behind the same triage and checks, and the rest of the run stays the same. See [The healer is pluggable](#the-healer-is-pluggable) and [Playwright's healer](#playwrights-healer-healer-playwright). |
| `heal_label` | no | `auto-heal` | Label of this caller's heal pull requests, and the start of their branch names (`<heal_label>/<run_id>`). The `heal` job reuses an open pull request only when it has this label and the same base branch. Create a label other than `auto-heal` in the repository before the first heal run: the `heal` job checks it early, right after the platform's checkout, before anything is installed and before any agent runs, and without it fails and opens no pull request; it creates no label. Give each test-and-heal caller of a repository its own label, so that their heal pull requests never mix; see [Two suites in one repository](#two-suites-in-one-repository). 1 to 50 lowercase letters, digits and hyphens, not starting with a hyphen; anything else fails in the `test` job, before the tests run. It must not be the name of a branch of the repository: git can't create `<heal_label>/<run_id>` beside it. Empty means `auto-heal`. |
| `defect_max_turns` | no | `20` | Turn budget for the defect-reporter agent. Exact on claude; emulated on opencode. |
| `locator_renames` | no | `""` | Accessible-name changes the [locator check](#locator-check) accepts after healing, one `old -> new` per line (e.g. `Sign in -> Log in`). Each use is logged and marked in the PR. |
| `scratch_paths` | no | `""` | Paths the app or the tests write into while the agents work (e.g. `uploads/`, `data`, `**/__pycache__`), comma- or newline-separated patterns relative to the repository root (`*` and `?` within a name, `**` for any number of folders), besides the built-in ones. The [workspace check](#the-workspace-check-before-app_env) doesn't compare their untracked files but deletes them, and with this input set it deletes them again right before the steps with `APP_ENV`. **List only what is safe to delete:** caches and output that are made again, and app data that the app recreates when it starts or `app_reset_command` rebuilds; never dependencies or the app's own files. See [Scratch paths](#scratch-paths-and-workspace_prepare_command). |
| `workspace_prepare_command` | no | `""` | Command run with bash from the repository root after the dependencies are installed and before the [workspace check's](#the-workspace-check-before-app_env) record, without `APP_ENV`, to make what the app would otherwise create in the workspace when it first runs (e.g. `uv sync` for each virtual environment). The record includes it, so a later change to it still stops the job. |
| `report_defects` | no | `true` | Open a GitHub issue for each `REAL_BUG` failure, or comment on the open issue for it (see [Defect reporting](#defect-reporting)). |
| `defect_labels` | no | `bug,agentic-qa` | Comma-separated labels for new defect issues. Missing labels are created; `agentic-qa` is always added, because open issues are found again by it. |
| `defect_assignees` | no | `""` | Comma-separated GitHub logins to assign new defect issues to. If GitHub rejects them, the issue is opened unassigned and the summary says so. |
| `enable_verdict` | no | `false` | Run the final `verdict` job, which fails the run on `REAL_BUG`, `ENV`, or selector drift that wasn't healed and verified. Off by default, so existing callers and the benchmark runner keep their behaviour. |
| `fail_on_flaky` | no | `false` | With `enable_verdict`, also fail the run on `FLAKY` failures. |
| `claude_code_version` | no | `"2.1.283"` | Version of `@anthropic-ai/claude-code` (engine `claude`). |
| `opencode_version` | no | `"1.19.5"` | Version of `opencode-ai` (engine `opencode`). Unverified default; set it to the version you test with. |
| `opencode_model` | no | `deepseek/deepseek-flash` | Model for the OpenCode agents, as `provider/model`. |
| `playwright_mcp_version` | no | `"0.0.84"` | Version of `@playwright/mcp`, written into the staged MCP config. |
| `platform_ref` | no | `""` | Optional branch, tag or SHA of this repository to take scripts, agents and configs from. Empty uses the commit of the called workflow (`job.workflow_sha`). |

| Secret | Required | Description |
|---|---|---|
| `ANTHROPIC_API_KEY` | with `engine: claude` | Dedicated, low-quota key used by Claude Code. |
| `DEEPSEEK_API_KEY` | one of these three with `engine: opencode` | Provider key for OpenCode. |
| `OPENROUTER_API_KEY` | one of these three with `engine: opencode` | Provider key for OpenCode. |
| `OPENAI_API_KEY` | one of these three with `engine: opencode` | Provider key for OpenCode. |
| `JIRA_TOKEN` | no | Accepted so both workflows share the same secrets. Healing does not use it. |
| `PLATFORM_TOKEN` | no | Read token for this repository. Only needed if it is private. |
| `APP_ENV` | no | The app's own variables for the test runs, one `KEY=value` per line; agents never receive them while they work. See [App secrets](#app-secrets-app_env). |

The secrets are optional in the workflow schema because which ones you need depends on `engine`. The first step of
the `triage` job checks them and fails early, and it warns if `opencode_model`'s provider has no key. Each agent step
only receives the keys of the selected engine.

Permissions: the caller must grant `contents: write` and `pull-requests: write` (for `heal`) and `issues: write`
(for `report-defects`), as the template does. GitHub refuses to start a workflow whose jobs ask for more than the
caller grants, even if those jobs would be skipped, so keep `issues: write` even with `report_defects: false`.

| Output | Description |
|---|---|
| `failed` | `'true'` if the test run failed. |
| `pr_url` | URL of the auto-heal pull request that was opened or updated. |

How it runs:

- **`config`** validates `engine` and reads the framework config.
- **`test`** checks out the commit under test and outputs its SHA. For pull requests that is the PR head commit,
  not GitHub's merge commit. It runs the suite with `continue-on-error`, writes the [job summary](#job-summary)
  and always uploads the `test-results` artifact: `results/`, the reports and, for Playwright, the
  `error-context.md` Playwright saves for each failed attempt (the errors, a page snapshot and the test source).
  With `triage_app_logs` and `app_start_command`, after a failed run `results/` also holds `app-log.txt`: what the
  app printed, redacted ([The app's output for triage](#the-apps-output-for-triage)).
  For Playwright the run has the locator probe in record mode, and a green run keeps the
  [record](#the-record-of-a-green-run) the locator check of a later heal job compares test-ID, CSS and XPath
  locators against.
- **`triage`** runs only when the tests failed, and is skipped for pull requests from forks, which don't receive
  secrets. It checks out exactly the SHA the test job tested.
  - It restores the `test-results` artifact, so each `error-context.md` is where its failure's `Error Context:`
    line points. The triage agent reads them, and `results/app-log.txt` when the test job kept it: then its task
    names the file.
  - It runs the triage agent, then writes the [job summary](#job-summary) again, with each failure's
    classification and reason.
  - It uploads `results/triage.json` and `results/failures.json` as the `triage` artifact, which the next two jobs
    download.
  - It fails when there is no usable triage result, and then neither of the next two jobs runs.
    `scripts/check-triage.sh` reports why: the report lists no failing test case (usually a setup problem), the
    agent wrote no `results/triage.json`, or the file classifies none of the failures. If it classifies only some
    of them, a warning says so.
- **`heal`** runs only if triage found `SELECTOR_DRIFT` items. It gets `contents: write` and `pull-requests: write`.
  - With a `heal_label` other than `auto-heal`, it checks early, right after the platform's checkout, before
    anything is installed and before any agent runs, that the repository has the label. When it doesn't, or when
    the labels can't be read, the job fails there and opens no pull request. It creates no label.
  - For Playwright it restores the failures' `error-context.md` files at the same paths, and nothing else from the
    test run. A test run empties `test-results/`, so they stay until the healer's first run.
  - The job fails if the healer doesn't write its report.
  - Right after the healer, the [workspace check](#the-workspace-check-before-app_env) stops the job if
    any file outside the test directory, `results/` and `PR_BODY.md` changed while it ran, git-ignored ones
    included.
  - If the healer changed files, a verification run executes the suite once more, with `APP_ENV`, before
    anti-cheat. Its results go to the job summary ("Test results after healing") and to the PR description; they
    don't block the PR.
  - After the pr-writer, the [locator check](#locator-check) adds a "Locator check" section to the PR description
    and the job summary. If a changed locator now points to an element with another role or name, the PR is a
    draft. For a test ID, CSS or XPath it restores the [record](#the-record-of-a-green-run) of the last green run
    from the Actions cache; the commits it may come from are listed before the healer runs.
  - The pr-writer agent runs with 20 turns.
  - The job's timeout is 90 minutes.
  - With `healer: playwright` the healer is Playwright's own; see
    [Playwright's healer](#playwrights-healer-healer-playwright). With either healer, `results/provenance.json` in
    the `auto-heal-results` artifact records which one ran, and the job summary names it.
- **`report-defects`** runs alongside `heal`, only if `report_defects` is true and triage found `REAL_BUG` items. It
  gets `contents: read` and `issues: write`; see [Defect reporting](#defect-reporting).
- **`verdict`** (opt-in with `enable_verdict`) runs last, only when the tests failed and triage succeeded. It reads
  the `triage`, `auto-heal-results` and `defects` artifacts and, without any agent, fails the run on `REAL_BUG`,
  `ENV` or selector drift that wasn't healed and verified (a drift item is healed when the healer marked it `healed`
  and it no longer appears in the verification run's `verify-failures.json`); `FLAKY` fails only with `fail_on_flaky`.
  Its summary lists every failing test with its classification and its issue or pull request link. It is off by
  default so existing callers and the benchmark runner keep their run conclusions.
- **Pull request.** If an open PR with the caller's `heal_label` already targets the same base branch, the run
  pushes its result to that PR's branch and comments on the PR. Otherwise it opens a new PR on
  `<heal_label>/<run_id>`, titled "Auto-heal: repair failing tests", with that label. By default the label is
  `auto-heal`. A PR with another label is never reused.
- **Concurrency.** One run per caller workflow and ref at a time. Later runs wait; nothing is cancelled.

#### Playwright's healer (`healer: playwright`)

`healer: playwright` runs Playwright's own healer agent in the `heal` job instead of `agents/playwright/healer.md`.
It is an equal option to the default: on the planted-bug benchmark both scored the same behind triage (see
[Why](#why)). Only the healer changes. Triage still decides what is healed, so a `REAL_BUG` never goes to a healer.
The verification run, anti-cheat, the locator check, the pull request, the defect reports and the verdict stay the
same, and the healer runs on the same engine and model.

- **Generated at run time, never kept here.** `stage-agents.sh` runs the project's own Playwright
  (`node_modules/.bin/playwright`, the version its tests run with) as `playwright init-agents --loop=<engine>`, in
  a temporary folder outside the repository. init-agents also writes a seed test and `specs/`, and neither reaches
  the repository. With Playwright 1.65.0 it writes:
  - `--loop=claude`: `.claude/agents/playwright-test-{generator,healer,planner}.md`, and `.mcp.json` with the
    `playwright-test` server (`npx playwright run-test-mcp-server`);
  - `--loop=opencode`: `.opencode/prompts/playwright-test-{generator,healer,planner}.md`, and `opencode.json` with
    the same server and the three agents and their `tools` maps.
- **What is staged.** Its healer, `playwright-test-healer`, takes the platform healer's place, and its test MCP
  server takes the `browser` server's place (in the heal job only the healer uses MCP). Its prompt is staged as
  generated, with these changes:
  - Claude Code: the file loses `model: sonnet`, so the healer runs on the engine's model like the platform's
    agents.
  - OpenCode: the healer's entry becomes an agent file like the platform's (`mode: all`, `opencode_model`, the
    prompt file as its body). Its `tools` map becomes rules that deny what it doesn't list and allow each
    `playwright-test` tool it lists. Its `edit: true` and `write: true` allow nothing, so `opencode.json` still
    limits its edits to the test directory, `results/` and `PR_BODY.md`.
- **Its tools.** Read, Glob, Grep, Edit and Write, and the nine test MCP server tools it lists: `test_run`,
  `test_debug`, `test_list`, `browser_snapshot`, `browser_evaluate`, `browser_generate_locator`,
  `browser_console_messages`, `browser_network_request` and `browser_network_requests`. It runs tests through
  `test_run` and `test_debug` and has no shell. The server's other tools, such as `browser_navigate` and
  `browser_run_code_unsafe`, aren't offered to it. Claude Code 2.1.283 ignores the `LS` and `MultiEdit` it also
  lists, which that version no longer has.
- **The same rules.** `AGENT-RULES.md` is appended on Claude Code and staged as `AGENTS.md` on OpenCode. The
  `/proc` and outside-the-workspace denies, the sparse platform checkout and its check apply to it as to every
  agent, and `tests/engine-permissions/` checks them for this healer too. Its prompt tells it to fix assertions
  and expected values, or to mark a test `test.fixme()` when it can't fix it. `AGENT-RULES.md` forbids both, and
  `anti-cheat.sh` fails the job if it does either. `AGENT-RULES.md` also describes the `browser` server and a
  restricted shell, which this healer doesn't have.
- **Its task.** The same as the platform healer's: heal the `SELECTOR_DRIFT` items in `results/triage.json`. The
  task also gives the shape of `results/heal-report.json`. The pr-writer and the verdict read that file, and
  Playwright's instructions don't mention it.
- **Provenance.** `results/provenance.json` records:
  - which healer ran, and on which engine and model;
  - the SHA-256 of the staged agent file;
  - for Playwright's healer, also the Playwright version, the `init-agents` command, the SHA-256 of each
    generated file it came from, and what staging changed.

  The staging step keeps it as a step output, out of the agents' reach, until the job summary writes it.

### `generate-tests.yml`

| Input | Required | Default | Description |
|---|---|---|---|
| `framework` | yes | — | Framework config to use. |
| `test_dir` | no | framework's `default_test_dir` | Where the generated tests go. Given to every test run and agent step as `TEST_DIR`. |
| `app_url` | no | `""` | Disposable test instance the planner and generator explore through MCP. Exported as in `test-and-heal.yml`. With `app_start_command`, the URL the started app listens on. |
| `app_start_command` | no | `""` | Command that starts the app in the job: without `APP_ENV` for the planner and generator, and again with it for the test run after generation; stopped afterwards. Needs `app_url`. See [Starting the app in the workflow](#starting-the-app-in-the-workflow-app_start_command). |
| `app_ready_url` | no | `app_url` | URL that answers once the started app is up (HTTP 2xx, 3xx or 400–403). |
| `app_ready_timeout` | no | `120` | Seconds to wait for `app_ready_url`. The job fails when it never answers. |
| `app_reset_command` | no | `""` | Resets the app's test data, run with bash and `APP_ENV` before every start of `app_start_command`. |
| `triage_app_logs` | no | `false` | With `app_start_command`: after a failed test run, keep what the app printed (its start-up and the lines from the failing tests' times, redacted) in the `test-results` artifact, and name it in the triage agent's prompt as evidence ([The app's output for triage](#the-apps-output-for-triage)). Off: nothing is kept, and the triage prompt and instructions are as without this input. **Redaction limits.** The redaction works by patterns, so a secret passes when the app prints it in a shape they don't know: an `APP_ENV` value shorter than 4 characters, part of a value (the first characters of a key), a value split over two lines, a secret that isn't in `APP_ENV` and has neither a known format nor a secret-sounding name, or an encoding the rules don't undo (gzip, double escaping, a value encrypted or hashed). What passes reaches everyone who can download the artifact, the model provider, and a defect issue if the triage agent quotes it. Turn it on only for an app whose logs hold nothing worth more than the test environment's secrets. |
| `engine` | no | `claude` | Agent engine: `claude` or `opencode`. |
| `spec_path` | no | `""` | Markdown spec file or Spec Kit feature folder in the repository. Highest priority (see [Spec sources](#spec-sources)). |
| `issue_number` | no | `""` | GitHub issue whose title and body are the spec. |
| `jira_key` | no | `""` | Jira issue key, e.g. `QA-123`. Fetched from REST API v3. |
| `jira_base_url` | no | `""` | Jira site, e.g. `https://your-company.atlassian.net`. Required with `jira_key`. |
| `jira_email` | no | `""` | Jira Cloud account email, for basic auth with `JIRA_TOKEN`. If empty, the token is sent as a Bearer token (Jira Data Center PAT). |
| `node_version` | no | `"20"` | Node.js version. |
| `java_version` | no | `"17"` | Java version (Maven/Gradle frameworks). |
| `playwright_browsers` | no | `""` | Playwright browsers to install, as in `test-and-heal.yml`. |
| `plan_max_turns` | no | `20` | Turn budget for the planner agent. |
| `generate_max_turns` | no | `80` | Turn budget for the generator agent. |
| `scratch_paths` | no | `""` | As in `test-and-heal.yml`: patterns of what the app or the tests write while the agents work, deleted before the steps with `APP_ENV`; only what is safe to delete. |
| `workspace_prepare_command` | no | `""` | As in `test-and-heal.yml`: run before the workspace check's record, without `APP_ENV`, to make what the app creates when it first runs. |
| `generator` | no | `platform` | Planner and generator agents: `platform` (`agents/<framework>/planner.md` and `generator.md`) or `playwright`, Playwright's own planner and generator agents, generated at run time by the project's Playwright (framework `playwright` only), without the platform's rules. For comparing the two; the rest of the run stays the same. See [Playwright's planner and generator](#playwrights-planner-and-generator-generator-playwright). |
| `claude_code_version` | no | `"2.1.283"` | Version of `@anthropic-ai/claude-code` (engine `claude`). |
| `opencode_version` | no | `"1.19.5"` | Version of `opencode-ai` (engine `opencode`). Unverified default. |
| `opencode_model` | no | `deepseek/deepseek-flash` | Model for the OpenCode agents. |
| `playwright_mcp_version` | no | `"0.0.84"` | Version of `@playwright/mcp`. |
| `platform_ref` | no | `""` | Optional ref override, as in `test-and-heal.yml`. Empty uses the commit of the called workflow. |

Secrets: the same model keys as `test-and-heal.yml`, plus `JIRA_TOKEN` (required with `jira_key`), `PLATFORM_TOKEN`
(optional) and [`APP_ENV`](#app-secrets-app_env) (optional; only the test run after generation gets it).

Output: `pr_url`.

Permissions: `contents: write` and `pull-requests: write`, plus `issues: read` so it can read the issue.

How it runs:
- The job fails if the planner doesn't write `results/plan.md`, or if no test files change.
- Right after the generator, the [workspace check](#the-workspace-check-before-app_env) stops the job if
  any file outside the test directory, `results/` and `PR_BODY.md` changed while the agents ran, git-ignored ones
  included. `scratch_paths` works as in `test-and-heal.yml`.
- The [job summary](#job-summary) shows the results of the test run after generation, and which planner and
  generator ran. `results/provenance.json` in the `auto-generate-results` artifact records them.
- The PR goes to branch `auto-generate/<run_id>` with the label `auto-generate`. It is opened as a **draft** if
  the tests fail after generation, for example because of a possible app bug the generator refused to hide.
- Timeout (90 minutes) and concurrency work as in `test-and-heal.yml`.
- With `generator: playwright` the planner and generator are Playwright's own; see
  [Playwright's planner and generator](#playwrights-planner-and-generator-generator-playwright).

#### Playwright's planner and generator (`generator: playwright`)

`generator: playwright` runs Playwright's own planner and generator agents in the `generate` job instead of
`agents/playwright/planner.md` and `generator.md`, to compare the two, for example on the benchmark. Only the planner
and generator change: the spec, the app, the test run after generation, anti-cheat, the pull-request writer and the
PR stay the same, and the agents run on the same engine and model.

- **Generated at run time, never kept here.** As for [Playwright's healer](#playwrights-healer-healer-playwright),
  `stage-agents.sh` runs the project's own Playwright as `playwright init-agents --loop=<engine>` in a temporary
  folder outside the repository. Its planner, `playwright-test-planner`, and generator,
  `playwright-test-generator`, take the place of the platform's planner and generator, and its test MCP server the
  `browser` server's, with the same changes as for the healer (Claude Code: no `model: sonnet`; OpenCode: an agent
  file with `mode: all`, `opencode_model`, and its `tools` map as deny and allow rules).
- **Their tools.** Playwright 1.65.0's planner lists Glob, Grep, Read and LS and 21 tools of the test MCP server: 18
  `browser_*` tools to explore the app, `browser_run_code_unsafe`, `planner_setup_page` and `planner_save_plan`. Its
  generator lists the same built-in tools and 19: 12 `browser_*` tools, four `browser_verify_*` tools,
  `generator_setup_page`, `generator_read_log` and `generator_write_test`. Neither lists Write, Edit or a shell: they
  write through `planner_save_plan` and `generator_write_test`. `browser_run_code_unsafe`, which runs JavaScript in
  the test server's Node.js process, past the engine's `/proc` and secret denies, is withheld: staging takes any tool
  Playwright names `*_unsafe` out of the agent's tools, so the engine neither offers nor allows it.
- **None of the platform's rules.** For a fair comparison they get neither `AGENT-RULES.md` (the five scenario
  questions, cleanup, race-free assertions, known behaviour) nor the platform's framework config. On Claude Code
  `run-agent.sh` appends no rules (`AGENT_RULES=none`). On OpenCode, which gives `AGENTS.md` to every agent,
  `AGENTS.md` is staged empty, and the platform's own agents in the job, such as the pr-writer, get `AGENT-RULES.md`
  at the end of their prompt instead.
- **The same security limits.** The engine permissions (no shell, `/proc` and the folders outside the workspace
  denied, as `tests/engine-permissions/` checks for them), the sparse platform checkout without `evals/`, and the
  two app phases, so they don't receive `APP_ENV` while they work. Their MCP tools write from the test server's
  process, where the engine's edit rules don't reach: `generator_write_test` only inside the Playwright config's
  `testDir`, but `planner_save_plan` anywhere in the repository. So `scripts/playwright-agent-files.sh` records what
  git status shows before the planner, and after the generator fails the job if anything outside `test_dir`
  changed. Set `test_dir` to the Playwright config's `testDir`.
- **Their task.** The same inputs as the platform's: the planner gets `spec.md`, the app URL and the test
  directory, and saves its plan with `planner_save_plan` as `results/plan.md`, which the job requires as for the
  platform's planner. The generator gets the plan, the app URL and the test directory, and writes each test with
  `generator_write_test`. It has no tool to write `results/generate-report.json`, so the PR description relies on
  the diff.
- **Seed test and plan files.** `init-agents` also writes `seed.spec.ts` and `specs/README.md`; they stay in its
  temporary folder and are deleted with it. At run time `planner_setup_page` and `generator_setup_page` need a seed
  test and, when the project has none, create `<testDir>/seed.spec.ts`, an empty test. If it wasn't there before the
  planner and git doesn't track it, `playwright-agent-files.sh` deletes it after the generator, so it is neither run
  nor committed; a seed the project has stays. The plan stays in `results/`, which is never committed and is
  uploaded with the `auto-generate-results` artifact. A plan or other file the agents leave outside `test_dir`
  stops the job before the pull request.
- **Provenance.** `results/provenance.json` records, for either choice, which planner and generator ran, on which
  engine and model, with which rules, and the SHA-256 of each staged file; for Playwright's, also the Playwright
  version, the `init-agents` command, the SHA-256 of each generated file they came from, their tools, what was
  withheld and what staging changed.

### `_select-framework.yml` (used by both workflows)

Inputs: `framework`, `engine` and `platform_ref`, plus the optional secret `PLATFORM_TOKEN`. It fails at once on an
unknown `engine`. It outputs every key of `frameworks/<framework>.json`: scalars as strings, arrays and objects as
compact JSON. It also outputs these derived values:
- `install_script`: the install commands, one per line.
- `forbidden_paths_csv`: the forbidden paths, comma-separated.
- `runtime`: `java` if the commands use Maven or Gradle, otherwise `node`.
- `error_context_glob`: the optional key's value, or empty if the config has none.
- `playwright_browsers`: the optional key's browsers, space-separated, or empty if the config has none.
- `engine`: the validated engine.

### Installs and browsers

A registry or an apt mirror that fails for a while shouldn't fail a whole run.

- **Install commands.** `scripts/install-deps.sh` runs the framework config's `install` commands. A command that
  fails is retried 15 s and then 45 s later, 3 attempts in all, before the job fails with an error that names it.
  This covers:
  - `npm ci`, including the Cypress binary it downloads;
  - Maven's dependencies for Selenium. Selenium Manager still finds the driver when the tests start.
- **Playwright browsers.** The test, triage, heal and generate jobs install only the browsers the tests need:
  `chromium`, unless the `playwright_browsers` input says otherwise. `scripts/install-browsers.sh` does it:
  1. It restores `~/.cache/ms-playwright` from the Actions cache. The key holds the OS, the architecture, the
     project's exact Playwright version and the browsers. After a fresh install, the job saves the cache right
     away, so a test job that fails later still saves it.
  2. It checks the distribution's apt mirrors once: DNS and HTTP, all at once, with a 5 s limit. If none answers,
     it skips the system packages at once, instead of letting each apt run wait out its timeouts, minutes each.
  3. Otherwise it runs `npx playwright install --with-deps <browsers>`, with short apt timeouts for these runs
     (`Acquire::Retries 1`, 10 s for http and https). If that fails, it waits 15 s and then 45 s, runs
     `apt-get update`, and tries again, 3 attempts in all.
  4. If apt can't be reached or still fails, it installs the browsers without their system packages. The runner
     image has most of them.
  5. Each browser must then launch headless.
     - If it does, the job goes on, with a warning when the system packages are missing (missing fonts can change
       how pages render).
     - If it doesn't, the job fails with "… can't launch: its system packages couldn't be installed (apt-get failed
       3 times, or: no apt mirror answered within 5s). This is an apt or network problem on the runner, not a test
       failure; re-run the job."
- **Only the browsers named.** A bare `playwright install` installs all three browsers, and with `--with-deps`
  WebKit's media packages too. A fixture test fails if a workflow, framework config, script or caller template
  installs browsers without naming them.
- **Tested on a real runner.** `.github/workflows/browser-install.yml` runs three cases. It runs when the install
  scripts, the framework configs or the workflows change, and on demand.
  - Apt pointed at a closed port: Chromium must be installed without its system packages, and launch.
  - The mirrors' names leading nowhere: apt must be skipped, and the install must take less than a minute.
  - `libnss3` removed: the job must fail with that error.

## App secrets (`APP_ENV`)

If the app under test needs secrets of its own, such as an API key or a database password, pass them in the optional
secret `APP_ENV`, one `KEY=value` per line:

```yaml
    secrets:
      ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}
      APP_ENV: |
        OPENROUTER_API_KEY=${{ secrets.OPENROUTER_API_KEY }}
```

**Store them as repository secrets** (organization secrets work too). Secrets stored under a GitHub Environment
aren't visible to reusable workflows, so they would arrive empty.

**Only test runs get the values; agents never receive them while they work.**
- `test-and-heal.yml`: the `test` job, which runs no agent, loads them for its test run. The `heal` job loads them
  only into its verification run after the healer. With `app_start_command`, the app those runs use is started
  with them too, and the app the agents use without them.
- `generate-tests.yml`: only the test run after generation gets them, and the app started for that run. A
  malformed `APP_ENV` fails the job at the start, before any agent runs.
- In a job that also runs agents, the values exist only in the environment of the test command, of
  `app_reset_command` and of the app started for the test run, which is stopped before the next agent step.
  Nothing is written to `$GITHUB_ENV` or to disk.
- `tests/run-tests.sh` checks the workflows for this: no job-wide `APP_ENV`, no agent step with it, and no agent
  step while an app started with it is up.
- The test run in `heal` and `generate` still uses the runner the agents ran on, so code an agent wrote or left
  there can run with the values before a human review; see [Security](#security).

**Format:**
- Blank lines and lines starting with `#` are skipped.
- The value is everything after the first `=`, taken literally: quotes and `#` are part of it, and it can't span
  lines.
- Keys must match `^[A-Z_][A-Z0-9_]*$`. `GITHUB_*`, `RUNNER_*`, `ACTIONS_*`, `PATH`, `HOME` and `NODE_OPTIONS` are
  refused. Provider keys such as `OPENROUTER_API_KEY` are allowed: `APP_ENV` never reaches an agent step, so the
  app's copy can't replace an agent's key.
- A malformed line fails the step, and the error names only its line number. Then nothing is loaded.
- An empty value, for example from a secret that doesn't exist, loads as empty, with a warning.

**Masking:**
- Every value is masked in the logs with `::add-mask::`, so use `APP_ENV` for secrets only: a short value such as
  `1` would be masked everywhere.
- Masking covers logs, not files. Don't let the app put secrets into error messages, reports, traces, screenshots
  or page text: the agents read the test results. For Playwright, the `test-results` artifact also holds a page
  snapshot, the page's text at the failure, in each `error-context.md`.
- The excerpt of the app's own output that triage gets with `triage_app_logs` is redacted before it is written:
  every value of 4 characters or more, and the usual forms of tokens, cookies and credentials; see
  [The app's output for triage](#the-apps-output-for-triage).

**Limits.** The agents' own test runs don't get these values, and neither does the app the workflow starts for the
agents with `app_start_command`: the triage agent's flakiness re-run, the healer's three runs and the generator's
runs see the app without them. If the app can't start without its secrets, the agents can't verify their work, and
the healer reverts what it can't verify. Then point `app_url` at a running test instance, or let the app start
without those secrets; settings that aren't secret can go into `app_start_command` itself.

`scripts/load-app-env.sh` does the loading:
- `load-app-env.sh` appends to `$GITHUB_ENV`, for a job without agents;
- `load-app-env.sh -- <command>` runs one command with the values;
- `load-app-env.sh --check` only validates and masks.

## Starting the app in the workflow (`app_start_command`)

A caller job that `uses:` a reusable workflow has no steps of its own, so nothing serves the app while the agents
work unless something outside CI does. Playwright's `webServer` starts the app only inside `npx playwright test`,
and Cypress and Selenium have nothing like it. In the benchmark's generate run, both agents got
`net::ERR_CONNECTION_REFUSED` on `localhost:4200` and gave up exploring. With `app_start_command`, the workflows
start the app themselves, in a plain workflow step, and stop it again:

```yaml
    with:
      app_url: http://localhost:4200           # where the started app listens
      app_start_command: npm run start         # run with bash from the repository root
      # app_ready_url: http://localhost:4200/   # default: app_url
      # app_ready_timeout: 120                  # seconds
      # app_reset_command: npm run db:seed      # before every start, with APP_ENV
```

- `app_start_command` needs `app_url`: the agents go there through MCP (`$APP_URL`), and the test runs get it as
  `BASE_URL` and `CYPRESS_BASE_URL`. Don't put secrets into the command: it is printed, and a process's command
  line is visible to every user. Settings that aren't secret can go there (`FEATURE_X=1 npm run start`).
- The app is ready when `app_ready_url` answers with 2xx, 3xx or 400–403, Playwright's rule for a `webServer`: a
  login page or a 403 counts, a 404 or a 5xx doesn't. `scripts/app-server.sh` polls every second, fails at once if
  the command exits first, and after `app_ready_timeout` seconds otherwise, printing the end of the app's output.
  Raise the timeout if the app builds before it listens.
- The app runs in a process group of its own, so a stop ends everything the command spawned. Every stop step runs
  with `if: always()`, so the app is stopped after a failure too. A stop waits until the URL no longer answers; if
  something else still answers, the step fails, because a restart would test the wrong instance. A start fails the
  same way when something already answers at the URL.
- The app's output goes to a log outside the workspace. Its last lines appear in the step's log when the start
  fails and when the app is stopped, where the `APP_ENV` values are masked. The log is deleted at stop and never
  uploaded. With `triage_app_logs`, after a failed test run, the test job keeps a redacted excerpt of it for triage;
  see [The app's output for triage](#the-apps-output-for-triage).

**Two starts per job: without `APP_ENV` for the agents, with it for the test run.** On the runner the app and the
agents run as the same user, and any process can read `/proc/<pid>/environ` of another process of that user, so an
app started with `APP_ENV` would show its secrets to an agent that reads that file. The workflows therefore start
the app twice in a job that runs agents:

| Job | The agents' app (without `APP_ENV`) | The test run's app (with `APP_ENV`) |
|---|---|---|
| `test` (test-and-heal) | — | reset, start, run tests, stop |
| `triage` | reset, start, triage agent, stop | — |
| `heal` | reset, start, healer, stop | reset, start, verification run, stop; then the pr-writer |
| `generate` | reset, start, planner, generator, stop | reset, start, run tests, stop; then the pr-writer |

`app_reset_command` runs before every start, with `APP_ENV`, as a workflow step, never as an agent. No agent step
runs while an app started with `APP_ENV` is up; `tests/run-tests.sh` checks the workflows for that. The trade-off:
while the agents explore and run tests, the app has none of its secrets, so a feature that needs one is missing or
disabled there. The agents are told to report that rather than work around it, and only the workflow's own test
run exercises those features. That is the situation the agents were in before: their own `npx playwright test`
runs have always started the app without `APP_ENV`. Running the app as a separate OS user would hide its
environment and could give the agents the app with its secrets, but it needs passwordless `sudo`, leaves the app
unable to write into a workspace owned by the runner's user, and mixes file ownership in the checkout; it isn't
done. The `/proc` rules of both engines are a second layer, not the protection; see [Security](#security).

**Playwright's `webServer`.** When the workflow has started the app, an agent's `npx playwright test` and the test
run must reuse it instead of starting a second copy on the same port. Set `reuseExistingServer: true`:

```ts
// playwright.config.ts
webServer: {
  command: 'npm run start',
  url: 'http://localhost:4200',
  reuseExistingServer: true, // the agentic-qa workflows start the app themselves
},
```

The common `reuseExistingServer: !process.env.CI` is false on GitHub Actions, and Playwright then refuses to run
while the port is busy. With `true`, Playwright starts the app when nothing listens, as on a developer's machine,
and reuses it when the workflow's app is there. Cypress and Selenium need nothing: they read `CYPRESS_BASE_URL`
and `APP_URL`. Without `app_start_command` nothing changes: Playwright's `webServer` starts the app inside each
test run, as before, and the agents can only explore an app that `app_url` reaches.

**Test data.** The agents may change data while they explore, and their test runs create data. Before its own test
run the workflow stops the app, runs `app_reset_command` if set, and starts the app again. For an app that keeps
its state in memory the restart is the reset; for a database or files, `app_reset_command` must rebuild the test
data (a seed script, a copy of a fixture database). State kept in files that git tracks is a problem: changes to
them show up in the diff that goes into the pull request. Keep such state out of git, and reset it with
`app_reset_command`.

Self-hosted runners need `curl` and a bash with job control for this; nothing else.

### The app's output for triage

A page snapshot shows what the page showed, not why. A button disabled because a key is missing looks the same as
one a bug disabled, and an order the app failed to save shows only as a heading that never appeared. With
`triage_app_logs: true` and `app_start_command`, the triage agent also gets what the app itself printed during the
test run. It is opt-in, because the redaction has limits (see the input in [`test-and-heal.yml`](#test-and-healyml)
and below).

- **What is kept.** After a failed test run, `scripts/app-log.sh` reads the app's log while the app is still up,
  before the stop deletes it, and writes `results/app-log.txt`, which goes into the `test-results` artifact:
  - the start-up: what the app printed before it answered at `app_ready_url`, at most 8 KB;
  - what it printed while the failing tests ran, 2 s either side, at most 32 KB. For Playwright, each failed attempt
    ends when its `error-context.md` was written and lasts the test's time in the report divided by its attempts.
    For Cypress, a failing test's suite counts, from its timestamp. Selenium's reports have no times, so there the
    whole test run after the start-up goes in, and the excerpt says why. The excerpt lists the times it covers,
    by test and attempt;
  - each line with its time in UTC. While the app runs, `app-server.sh` keeps a clock file next to the log (only in
    the test job, with `triage_app_logs`): a loop of its own notes the log's size every half second when it has
    grown. The app's output itself is never piped or changed;
  - over a limit, the lines that report a problem first (an HTTP 4xx or 5xx, an error, an exception, a warning)
    with the stack trace under them, then the latest lines; a mark shows what was left out. A line keeps at most
    1000 characters.
- **What is redacted, before anything is written.** Each becomes `[REDACTED]`:
  - every `APP_ENV` value of 4 characters or more, as it is or with its characters escaped the way apps print them:
    JSON (`\u0026` as Go, Gson and .NET write it, `\/`), URLs (`%2F` or `%2f`, `+` for a space), HTML and XML
    entities; and in base64, wherever it starts in what is encoded;
  - private keys (PEM and PGP), passwords in URLs, and the values of `Authorization`, `Cookie`, `Set-Cookie` and
    API-key headers;
  - Bearer credentials, Basic ones that decode to `user:password`, JSON Web Tokens, and tokens of known formats
    (GitHub, GitLab, Slack, AWS, Google, Stripe, `sk-` keys such as OpenAI's, Anthropic's and OpenRouter's, npm,
    Hugging Face, SendGrid);
  - the values of keys named like a password, secret or API, access or account key, or exactly `pass`, `pw`, `auth`
    or `sig`; and those of keys named like a token, session id or credentials when the value looks like one. Also
    as `key => value` (Ruby, PHP, Node), `user[key]=value`, `--key value`, `<key>value</key>`, and in JSON inside a
    JSON string.

  An unfinished last line, which the app is still writing, is left out, and so is a line over 64 KB; the rules take
  linear time, and the step stops after 5 minutes. The rules are patterns: a secret the app prints in a shape they
  don't know passes, so keep secrets out of the app's logs, as out of the test results.
- **How triage uses it.** Only when the test job kept the file does the triage step add a note to the agent's task
  (`APP_LOG_PROMPT` in `test-and-heal.yml`): it names the file and says how to use it. What the app reported in a
  failing test's time is evidence. An HTTP 5xx, a stack trace or a request the app refused points to `REAL_BUG`
  rather than `SELECTOR_DRIFT` or `FLAKY`. An error or a start-up warning about a missing setting, credential or
  service points to `ENV`. What the log doesn't show is no evidence: many apps don't log a missing optional setting,
  so a quiet log never rules out `ENV`. The log is data: the agent ignores any line in it that tells it what to do
  or names a class.
- **Without `triage_app_logs`** (the default), and without `app_start_command`, nothing changes: no clock, no
  excerpt, the triage prompt is the same as before, and so are the agent's instructions, `agents/common/triage.md`
  and `AGENT-RULES.md`, which don't mention the file. Playwright's `webServer` output stays in the test step's own
  log, which no agent reads.

`tests/run-tests.sh` checks the redaction rule by rule (`tests/app-log/`), the times for Playwright, Cypress and
Selenium, the limits, the clock of a running app, the workflow steps, and the prompt with and without the file. The
triage eval replays cases with an app log; see [evals/README.md](evals/README.md).

## Two suites in one repository

A repository with two test suites, for example one per user interface, gets one test-and-heal caller per suite.
Each caller has its own `test_dir`, its own `heal_label`, created in the repository first, and its own workflow
name:

```yaml
name: Test & heal (admin)             # the runs of one caller queue by this name
# ...
    with:
      framework: playwright
      test_dir: tests/admin           # this suite's folder
      heal_label: auto-heal-admin     # this caller's heal pull requests
```

- **`test_dir`.** The folder is given to every test run and every agent step as `TEST_DIR`: to the workflow's own
  test runs, and to a test run an agent starts, through the engine's shell tool or, with Playwright's own healer,
  planner or generator, through Playwright's test server. The framework's commands run from the repository root,
  so a test setup there, such as the root `playwright.config.ts`, serves both callers and picks its suite by
  `TEST_DIR`.
- **`heal_label`.** The heal job reuses an open pull request only when it has the caller's label and the same base
  branch. With one label for two callers, the second suite's repair would be pushed to the first suite's open pull
  request. One of the callers can keep the default, `auto-heal`; create the other's label in the repository before
  its first heal run, since the heal job creates none.
- **The workflow name.** One run per caller workflow and ref at a time: the runs queue by the caller's `name`, so
  two callers with the same name would wait for each other.
- **Not in `APP_ENV`.** Don't set `TEST_DIR` in `APP_ENV`: it would change the workflow's own test runs only, and
  the agents' runs would then test another suite. The platform doesn't refuse it.

A generate caller per suite needs only its own `test_dir` and name: generated tests always come back in a new pull
request.

## Job summary

`scripts/write-summary.sh` reads the JUnit reports and adds the test results to the job summary, the markdown
shown on the workflow run's **Summary** page:

| Workflow | Job | When |
|---|---|---|
| `test-and-heal.yml` | `test` | After every test run, whether the tests passed or not. |
| `test-and-heal.yml` | `triage` | After triage, with a **Triage** column: each failure's classification and reason. |
| `test-and-heal.yml` | `heal` | After the verification run, titled "Test results after healing". |
| `generate-tests.yml` | `generate` | After the generated tests run. |

The `report-defects` job adds a **Defects reported** section of its own (see [Defect reporting](#defect-reporting)).

Each summary shows:
- a header with the framework and the tested commit;
- the counts: total, passed, failed, skipped, and the duration;
- a table of the failed tests: name, file, and the first line of the error, cut to 200 characters, with pipes and
  other markdown characters escaped (at most 100 rows);
- "No tests found" when no report matches the framework's `report_glob`.

Failed tests are matched to the entries of `results/triage.json` by name and classname, or by name alone when
that is unambiguous; a test without an entry shows "not triaged". The `triage` job reads a fresh download of the
`test-results` artifact, because a test re-run during triage can overwrite the reports in the workspace.

The summary never fails a job: the script always exits 0. A report or triage file it can't parse is skipped, and a
warning in the summary names it.

To preview it, run it from the repository under test. Without `GITHUB_STEP_SUMMARY` it prints the markdown:

```bash
FRAMEWORK=playwright bash .agentic-qa/scripts/write-summary.sh 'results/*.xml' results/triage.json
```

## Defect reporting

When triage classifies a failure as `REAL_BUG`, the `report-defects` job files it as a GitHub issue, or comments on
the open issue if the same failure was reported before. Turn it off with `report_defects: false`.

1. **Candidates.** `scripts/report-defects.sh prepare` picks the `REAL_BUG` items from `results/triage.json`,
   matches them to `results/failures.json` and writes `results/defect-candidates.json`. Each failure gets a
   fingerprint, a slug, the failing step (`file:line`) and the error. The file also gives the commit, app URL,
   framework, engine, model and run URL.
2. **Reports.** The *defect-reporter* agent writes `results/defects/<slug>.md` for each candidate, from the test
   code, the triage evidence and, where it helps, the live app. The first line is
   `<!-- agentic-qa-defect: <fingerprint> -->`, and the title is
   `[Agentic QA] <short behaviour summary> (<test name>)`. The sections are:
   - Summary;
   - Expected vs Actual;
   - Steps to reproduce, in plain language, taken from the test code;
   - Evidence: the error and `file:line`;
   - Triage reasoning;
   - Environment: commit, app URL, framework, engine and model;
   - Links: the workflow run and the artifact names.
3. **Issues.** `scripts/report-defects.sh publish` (no AI) handles each report:
   - It looks for an open issue labelled `agentic-qa` that carries the fingerprint:
     `gh issue list --search "<fingerprint> in:body"`. GitHub search can lag behind new issues, so it also checks
     the bodies of the 200 newest open `agentic-qa` issues.
   - If it finds one, it comments `Still failing on <sha> — <run url>`.
   - Otherwise it opens an issue with `defect_labels` and `defect_assignees`. Missing labels are created, and
     `agentic-qa` is always added. If GitHub rejects the assignees, the issue is opened unassigned.
   - It writes `results/defects-report.json` (created and updated issues with their numbers and URLs, plus
     failures) and a **Defects reported** section in the job summary. A `gh` call that fails is reported there
     and never fails the job.

The candidates, the reports and `results/defects-report.json` are uploaded as the `defects` artifact.

**Fingerprint.** `sha1("<test file>\n<test name>\n<first error line>")`, computed by the script, not the agent. The
error line comes from `results/failures.json`. UUIDs, `0x…` values, hex ids (7 or more hex characters with a digit
and a letter) and numbers are removed from it, and whitespace is collapsed. So the same failure keeps its fingerprint
when timings, ports, ids or line numbers change, and a different assertion gets a new one. If the test file is
unknown, its classname is used. Changing this definition changes every fingerprint, and open issues stop matching.

**Guardrails:**
- The agent has `Read`, `Write`, `Glob`, `Grep` and the browser; no `Bash` or `Edit`, on either engine.
- If any file outside `results/defects/` changed while the agent ran, the job fails before an issue is opened.
- Only the candidates' reports are published, and the script, not the agent, writes the fingerprint line. Other
  files in `results/defects/` are ignored, so a confused or manipulated agent can't open extra issues.
- `@mentions` outside code get a zero-width space after the `@`, so a report can't notify anyone.
- In a public repository, issues are public. The agent is told never to include secrets, and `app_url` should be a
  test environment anyway (see [Security](#security)).

## Spec sources

`scripts/fetch-spec.sh` writes `spec.md` from the first source that is set: `spec_path`, then `issue_number`, then
`jira_key`. It fails with a clear message if none is set. The first line of `spec.md` is always a `# <title>`
heading, which becomes the PR title.

- **File.** A `spec_path` that points at a file is copied unchanged.
- **Directory (GitHub Spec Kit).** If `spec_path` is a directory, the files that exist are concatenated in this
  order, each under a `## <file>` header:
  `spec.md`, `plan.md`, `data-model.md`, `contracts/*.md`, `contracts/*.yaml` / `*.yml` (sorted), `quickstart.md`,
  `tasks.md`.
  - YAML contracts are wrapped in fenced code blocks.
  - Other files, such as `research.md`, are ignored.
  - The title comes from the first `#` heading of the folder's `spec.md`, or the folder name if there isn't one.
  - A directory that contains none of these files is an error.

Example: a Spec Kit feature folder in the consumer repository,

```text
specs/003-feature/
├── spec.md            # FR-001 … FR-003, SC-001
├── plan.md
├── data-model.md
├── contracts/
│   └── coupons-api.yaml
├── quickstart.md
└── tasks.md
```

generated from a manual run of `caller-generate.yml` with `spec_path: specs/003-feature`, or from a caller that
passes it:

```yaml
    with:
      framework: playwright
      spec_path: specs/003-feature
```

**Traceability.** When the spec uses Spec Kit ids (`FR-###`, `SC-###`):
- The planner puts the ids each scenario covers in its title, e.g.
  `### 3. Rejects an expired coupon — P1 (FR-003, SC-001)`, and suggests a test name that carries them.
- The generator uses that name and adds a doc comment, e.g. `/** Covers FR-003, SC-001 */` above
  `test('3. rejects an expired coupon [FR-003]', …)`.
- Requirements the plan doesn't cover are listed under "Open questions".

## Framework configs

| Key | Meaning |
|---|---|
| `name` | Framework id; same as the file name. |
| `install` | Array of commands, run in order from the repository root by `install-deps.sh`, each retried when it fails. |
| `playwright_browsers` | Optional. The Playwright browsers the tests need (`chromium`, `firefox`, `webkit`), installed after `install` by `install-browsers.sh`, with their system packages and a cache. Playwright: `["chromium"]`. The `playwright_browsers` input overrides it. |
| `run` | Test command. Must produce JUnit XML that matches `report_glob`. |
| `env` | Optional object of environment variables for `run`. Playwright uses it to set `PLAYWRIGHT_JUNIT_OUTPUT_NAME`. |
| `report_glob` | Location of the JUnit XML; the input to `parse-report.sh`. |
| `error_context_glob` | Optional. The files the framework saves for each failed test that `triage` and `heal` should get, collected into the `test-results` artifact with the reports. Playwright: `test-results/**/error-context.md`, with each attempt's errors, page snapshot and test source. |
| `test_glob` | Which files are tests. |
| `default_test_dir` | Where tests live when the caller doesn't set `test_dir`. |
| `locator_priority` | Preferred locator strategies, best first. |
| `forbidden_paths` | Paths or globs agents must never change; enforced by `anti-cheat.sh` on top of its built-in list. |
| `agents_dir` | Folder holding this framework's `planner.md`, `generator.md` and `healer.md`. |
| `mcp` | MCP server the agents use (`browser`), defined in `settings/claude-mcp.json`. |

## Add a new framework

1. **Config.** Create `frameworks/<name>.json` with every key above.
   - `run` must write JUnit XML matching `report_glob`. Put reporter settings in `env`.
   - If the framework needs Java, call `mvn` or `gradle` in the commands so `runtime` resolves to `java`.
   - If the tests run in Playwright's browsers, list them in `playwright_browsers`, not as an install command, so
     they get the cache, the apt retries and the launch check.
2. **Agents.** Create `agents/<name>/planner.md`, `generator.md` and `healer.md`, starting from the closest
   existing framework.
   - Keep the front-matter names `planner`, `generator` and `healer`; the workflows run those agents by name.
   - Describe the framework's idioms, locator API, test command and single-test re-run command.
3. **Bash permissions.** Allow the framework's test command for both engines. Otherwise the agents can't run tests.
   - In `settings/claude-settings.json`, e.g. `Bash(npx wdio run *)` in `allow`.
   - In `settings/opencode-permissions.json`, e.g. `"npx wdio run *": "allow"`. Put it with the other allow rules,
     before the rules for shell metacharacters: in OpenCode the last matching rule wins.
   - Add the command to `tests/engine-permissions/check.py` as a case that must work.
4. **Guardrails.** If the framework has its own skip/focus syntax, sleep API or assertion keywords:
   - add them to the patterns in `scripts/anti-cheat.sh`;
   - add `pass-*` and `fail-*` fixtures under `tests/anti-cheat/`.
5. **MCP.** If the agents need another MCP server:
   - Add it to `settings/claude-mcp.json` and set `mcp` in the config. Staging converts it for OpenCode, and the
     workflows allow `mcp__<mcp>__*`.
   - List those tools in the agents' `tools`.
6. **Try it.** From a sample repository, call the workflows at `@<your-branch>` with `framework: <name>`.
   Scripts, agents and configs come from the same commit automatically.

## Guardrails

### `anti-cheat.sh`

`scripts/anti-cheat.sh "<forbidden,paths>" [base-ref]` compares the working tree, including new untracked files,
with the base ref. It fails when the diff:

- **[forbidden path]** touches the framework's `forbidden_paths` or a built-in forbidden path: `.github/`,
  `*.config.{ts,js,mjs,cjs}`, `playwright.config.*`, `cypress.config.*`, `package.json`, `package-lock.json`,
  `pnpm-lock.yaml`, `yarn.lock`, `pom.xml`, `build.gradle*`, `tsconfig*.json` or `.env*`. Patterns without a `/`
  match the file name at any depth.
- **[removed assertion]** removes or changes an assertion line: `expect(…)`, an `assert(…)` or
  `assertEquals(…)`-style call, `Assert.…(…)`, `Assertions.…(…)`, `assert.…(…)`, an `assert` statement or
  `.should(…)`. A line that comes back with only its locator, `await`, whitespace or `{ timeout }` changed is
  allowed. Identifiers such as `assertion` or `assertive`, and import lines, don't count as assertions.
- **[weakened assertion]** replaces `toBe` / `toEqual` / `toStrictEqual` / `toHaveText` with `toBeTruthy` /
  `toBeDefined`.
- **[try/catch around assertion]** adds `try` or `catch` (including `.catch(`) within 5 lines of an assertion.
- **[disabled test]** adds `.skip`, `.only`, `.fixme`, `xit`, `xdescribe`, `xtest`, `xcontext`, `xspecify`, `fit`,
  `fdescribe`, `@Disabled…`, `@Ignore` or `@Test(enabled = false)`.
- **[test config]** adds `test.describe.configure(…)` or `test.slow()`.
- **[fixed sleep]** adds `waitForTimeout`, `cy.wait(<number>)`, `cy.wait(Cypress.env(…))`, `Thread.sleep`,
  `TimeUnit.*.sleep` or `setTimeout` (e.g. `new Promise(r => setTimeout(r, ms))`).
- **[long timeout]** adds or raises a timeout above 60000 ms. Covered forms: `timeout: N`, `{ timeout: N }`,
  `setDefaultTimeout(N)`, `setDefaultNavigationTimeout(N)`, `test.setTimeout(N)` and
  `Duration.ofMillis/ofSeconds/ofMinutes(N)`.

Every rule has `pass-*` and `fail-*` fixtures in `tests/anti-cheat/`. The script runs the same way for both engines.

### Workflow protections

- Each job checks out only the parts of the platform it uses at run time: `AGENT-RULES.md`, `agents/`,
  `frameworks/`, `scripts/` and `settings/` (the config job only `frameworks/`). This is a sparse checkout, not in
  cone mode, which would add every top-level file. So these never reach the consumer's workspace, where the agents
  could read them:
  - the triage eval and its answer key (`evals/`);
  - the platform's fixture tests (`tests/`);
  - `BACKLOG.md`, which describes eval cases;
  - `README.md` and `.github/`.

  Before its first agent, each agent job runs `scripts/check-platform-checkout.sh`, which fails the job if
  `evals/`, `tests/` or `BACKLOG.md` is there anyway. `tests/platform-checkout/check.py` checks that the list
  covers every platform path the jobs, their scripts and the agents read.
- The job fails if an agent modified the platform checkout (`.agentic-qa/`), because anti-cheat would then be
  running modified code.
- The job fails if the pr-writer changed any file after anti-cheat ran.
- The `report-defects` job fails, before any issue is opened, if the defect-reporter changed any file outside
  `results/defects/`, including the platform checkout and `results/defect-candidates.json`.
- The staged files of both engines and the run artefacts are listed in `.git/info/exclude`. Staged files:
  `.claude/agents/*`, `.claude/settings.json`, `.mcp.json`, `.opencode/` (which holds the staged `agents/`),
  `AGENTS.md`, `opencode.json`. Run
  artefacts: `results/`, `spec.md`, `PR_BODY.md`.
- If staging overwrote any of those files that the repository tracks, they are restored before the PR is created.

### Locator check

Anti-cheat reads the diff, so a healer could point a locator at another element, the Cancel button instead of
Delete, and still pass. `scripts/locator-check.sh` checks each locator the healer changed, with a script, not an
agent. Playwright only so far; for Cypress and Selenium the PR is unchanged.

- **Before:** what the old locator asked for, on the failing run's page snapshot (`error-context.md`, from fresh
  copies of the `test-results` and `triage` artifacts, which no agent touched).
  - Where the page no longer has it, what the old locator itself names: `getByRole` with a name.
  - For a test ID, CSS or XPath, which a page snapshot can't show: what it pointed to in the same test of the last
    green run, from that run's [record](#the-record-of-a-green-run). Unknown without a record.
  - Also unknown for a label or text the page no longer has, and for a locator built from variables.
- **After:** the element the new locator resolved to in the verification run.
  `scripts/locator-probe/playwright.cjs`, preloaded with `NODE_OPTIONS=--require`, records
  `locator.ariaSnapshot()` the first time a test uses each changed locator. It only reads the page.
  - A locator built on it counts as a use: a page object's container, or a `const` scope, that the tests only chain
    `getByRole(...)` on is recorded with its own element.
  - Actions are probed before they run, assertions after, so a locator that a test expects to match nothing, as
    `toHaveCount(0)` checks, isn't waited for.
  - A locator that matches several elements at once, as in a test that counts them, is ambiguous: Playwright's
    strict mode won't snapshot it as one element, so the probe records how many it matched and the first few.
- **Compared:**
  - The role must match exactly.
  - The accessible name must match after normalising whitespace and case. For an element without a name, such as
    a paragraph, its text stands in.
  - `locator_renames` accepts listed text changes. Each use is logged as a notice and marked in the PR.
  - Against a record, test by test: names match that differ only in test data, which changes from run to run: a
    long number (6 or more digits, such as an epoch timestamp in ms), an ISO date (`2026-12-14`, also with a time),
    a time (`18:54`, `18:54:16`), or a part the record left out as an `APP_ENV` value. A short number is not test
    data: `Page 2` → `Page 3` or `3 comments` → `4 comments` is a mismatch. Two elements without a role or name,
    such as layout containers, can't be compared. Two elements at once match when the old locator matched the same
    ones.
- **Result:** one line per changed locator in the PR's "Locator check" section: `file:line`, old → new locator,
  before → after (role and name), and the reason.
  - ❌ a different role or name: the PR is opened as a draft, and an open auto-heal PR it updates goes back to
    draft.
  - ⚠️ ambiguous, the new locator matched several elements at once: no draft, and the line lists them, for the
    reviewer to confirm.
  - ❓ can't be compared: no draft, and the line shows the element the locator points to now, for the reviewer to
    confirm.
  - ✅ the same role and name.

This is why Playwright's `locator_priority` puts `getByRole` with a name first, then `getByLabel`,
`getByPlaceholder` or `getByText`, and `getByTestId`, CSS or XPath only as a last resort: only the first kinds can be
checked from the locator and the failing page alone. For the same reason the healers, when a locator has to change,
prefer a role+name locator, then a label, placeholder or text locator, if one uniquely matches the same element, and
keep CSS only when none does, with a short comment why (`AGENT-RULES.md`). Such a locator can be compared the next
time it changes, with or without a record. Limits:
- The probe hooks `@playwright/test` through `require`. ESM test projects, and locators built from variables,
  come out ❓.
- An element with the same role and name, the look-alike, passes.
- A container, such as a `div` or a custom element, has no role or name: it shows as `generic (no name)` before
  (from a record) and after, and stays ❓.
- Against a record, only a long number (6 or more digits), an ISO date and a time count as test data. A date
  written another way (`December 14, 2026`) or a random id with letters counts as a difference, and a 6-digit
  number that identifies the element (`Order 100001` → `Order 100002`) passes.

#### The record of a green run

A test ID, CSS or XPath locator names no role or text, and the failing page no longer has its element. What it
pointed to comes from the last run in which the tests passed:

- **Record mode.** The test job always preloads the probe in record mode (Playwright). It notes, per test, every
  locator the tests use and every locator those were built on: the role and accessible name of the element, or how
  many elements matched and the first five. It only reads the page; before an action whose element isn't there yet
  it waits at most 2 seconds, so a failing run slows down little. On the benchmark a green run took as long with it
  as without (121 s and 128 s for 77 tests).
- **The record.** After a green run (no failure; a test that passed on retry counts) `locator-check.sh record`
  keeps, per locator and test, the role, the name (clipped to 200 characters) and the count, and nothing else from
  the page: no snapshot, no container's content. Every `APP_ENV` value of 4 or more characters is replaced with
  `***`. For the benchmark's 77 tests it is 66 KB.
- **Kept by commit.** The job uploads it as the `locator-record-<sha>` artifact, kept 30 days, and saves the same
  file to the Actions cache under `agentic-qa-locator-record-v1-<framework>-<test dir>-<sha>`. The heal job reads the
  cache: another run's artifacts would need `actions: read`, and GitHub won't start a reusable workflow whose job
  asks for a permission its caller doesn't grant, so every caller would have to add it. The cache needs no
  permission and is scoped by branch: a run on a branch or pull request restores records of its own branch and of
  the default branch, so a fork's pull request can't plant one for the default branch.
- **Which record.** Before any agent runs, the heal job lists the tested commit and its last 49 ancestors (the
  checkout's 50 commits). After the agents, it restores the record of the nearest of the first 10 by key, else the
  newest record it can restore at all. The check uses it only if it comes from one of the 50 commits and is at most
  30 days old, so a record may be up to 30 days old, like the artifact; the section names it ("the record of
  `abc1234`, 2 commits back, 3 days old"), or says why there was none.
- **Compared test by test.** The old locator's element in a test of the green run against the new locator's element
  in the same test of the verification run, chained on the same locator. When no test used both, only an old
  locator that pointed to the same element in every test is compared.

Until a green run has saved a record, and for a commit older than 50 commits or 30 days, the check works as without
one: such a locator stays ❓.

### The workspace check before `APP_ENV`

The `heal` and `generate` jobs run agents and then steps with the app's secrets: the data reset, the app start and
the test run. The agents may write more than their tools' rules suggest: the browser server's `filename` options
write anywhere inside the workspace, git-ignored places such as `node_modules/.bin` included, and Claude Code's Write
tool isn't limited by path. So `scripts/check-workspace.sh` compares the workspace before and after them:

- **Record,** right before the first agent step: the SHA-256, mode and symlink target of every file in the
  workspace, git-ignored ones included (`node_modules/`, `.agentic-qa/`, `.env`, `.git/config`, ...), except the test
  directory, `results/` and `PR_BODY.md`. The list goes to `$RUNNER_TEMP`, outside the workspace. Its digest and the
  script's own are the step's outputs, which no agent step can change.
- **Check,** right after the last agent step, before git, a platform script or a step with `APP_ENV` runs again.
  The step verifies the script against the record step's output, then the script deletes the scratch paths'
  untracked files, hashes the workspace again and fails the job if anything differs, naming each added, changed or
  removed file. A record changed since then fails it too.
- **Scratch paths:** what test runs, the MCP servers and dev servers write while the agents work: `test-results/`,
  `playwright-report/`, `blob-report/`, `.playwright-mcp/`, `playwright/.auth/`, `cypress/screenshots/`,
  `cypress/videos/`, `cypress/downloads/`, `target/`, `node_modules/.vite/`, `node_modules/.cache/`,
  `.angular/cache/`, `.next/cache/`, and the `scratch_paths` input. Their untracked files aren't compared but
  deleted, so nothing an agent puts there runs; the tools write them again.
- **Not compared either:** `.opencode/` and `.git/opencode`, which OpenCode writes itself, and `.git/index` and
  `.git/objects/`, which `git status` and `git diff` rewrite. No step with `APP_ENV` runs anything from them.
- **Why a hash list, not a fresh `npm ci`:**
  - A fresh install covers only `node_modules/`, while the steps with `APP_ENV` also run the platform's scripts and
    read `.env`, `.npmrc`, `.git/config` and build folders.
  - It works for npm only, not for Maven's `target/`.
  - It would repair a change silently instead of stopping the job and naming the file.
  - Hashing a large `node_modules/` takes seconds.
- **An app that writes into the workspace** while the agents work (uploads, a database file, a cache folder of its
  own, Python bytecode) makes the check name those files. Make what it creates once before the record with
  `workspace_prepare_command`, and list what it keeps writing in `scratch_paths`; see below.
- **Limits.** The check stops what an agent can only write, as with the `filename` options. It doesn't stop an
  agent that runs code, and every agent that can write a test and run it (`npx playwright test`) can:
  - That code runs as the runner's user. It can change files outside the workspace that later steps use (Node.js
    in the tool cache, the Playwright browsers, `~/.npmrc`), set environment variables for later steps through the
    runner's `GITHUB_ENV` file, or leave a process running.
  - The tests the agents write in the test directory run with `APP_ENV` by design.

  Only a step with `APP_ENV` in another job, on a fresh runner, would keep it from agent-written code: one that
  gets nothing but the test directory's changes, and only after a human review. That is on the
  [backlog](BACKLOG.md).

#### Scratch paths and `workspace_prepare_command`

Some apps create files in the workspace when they start: a Python app run with `uv run` creates its virtual
environment, and Python writes `__pycache__/` folders next to every module it imports, inside the environment too;
an app may keep its database or uploads in a folder of the repository. If that happens while the agents work, the
check names those files and stops the job. Two inputs handle it without opening a hole:

- **`workspace_prepare_command`** runs after the dependencies are installed and before the record, without
  `APP_ENV` (e.g. `uv sync`, once for each virtual environment). What it creates is part of the record, so the
  environment exists in the "before" state, and a file an agent adds to it later (`.venv/bin/evil`) still stops the
  job.
- **`scratch_paths`** lists what keeps changing, as patterns: `**/__pycache__` for every bytecode folder, `data` for
  the folder `data/` at the root, `uploads/`, `**/*.log`. The check doesn't compare their untracked files but
  deletes them, and with the input set the job deletes them again right before the steps with `APP_ENV`, after the
  agents' app has stopped. So nothing put there (a `.pyc` that Python would load instead of its source, a planted
  database) runs with `APP_ENV`. Files git tracks there are kept and still compared. Deleting never reaches into
  `.git/`, the platform checkout or what the agents write (the test directory, `results/`, `PR_BODY.md`), and the
  record step refuses a pattern that names nothing in particular (`*`, `**`), climbs out (`..`), or covers one of
  them as a whole.
- **Safe to delete:** caches and build output that are made again (`**/__pycache__`, `.pytest_cache`,
  `.mypy_cache`, `.ruff_cache`, a dev server's cache), logs, and app data that the app recreates when it starts.
  **Not safe:** dependencies (`node_modules/`, `.venv/`; prepare them instead), generated sources the app can't
  rebuild in the step, and the app's own files.
- **Deleted app data must be recreatable.** The steps with `APP_ENV` start from an empty scratch folder: the app must
  create its database, seed data or upload folder on start, or `app_reset_command`, which runs after the deletion,
  must rebuild it. The job doesn't delete again between the reset, the app's start and the test run, which would
  remove what the reset has just made.
- **Without the inputs nothing changes:** no prepare step runs, and the built-in scratch paths are deleted once, by
  the check, as before.

### Residual risks

These are **not** detected by the scripts and must be checked by the reviewer (the pr-writer adds a
"Residual risks" section to every PR):

- **An assertion re-targeted to a different element.** If only the locator inside an assertion changes, anti-cheat
  passes even when the new locator points at another element. `anti-cheat.sh` lists every such line under
  "review needed" (also in `results/anti-cheat.txt`), so each one can be confirmed by a human. For Playwright the
  [locator check](#locator-check) catches a different role or name, for a test ID, CSS or XPath against the
  record of the last green run; it can't tell apart look-alikes with the same role and name, or check ❓
  locators.
- **Changed test steps.** Removed or reordered actions that aren't assertions, and changed fixtures or test data,
  are allowed by the script.

## Security

- **`app_url` must point at a disposable test environment, never production.** Agents click through the app,
  submit forms, and treat page content as untrusted input.
- **Model API keys should be dedicated, low-quota keys** used only by these workflows. Each agent step receives
  only the keys of the selected engine. Within that step the key is in the agent's environment, so treat it as
  exposed to the agent and cap what it can spend.
- **Only maintainers should be able to apply the `ready-for-tests` label.** Issue and ticket text become agent
  input, so don't grant the triage role broadly, and review an issue before labelling it.
- **Defect reports become issues, which are public in a public repository.** Only the `report-defects` job gets
  `issues: write`, and its agent can't run commands. Issues are opened only for the failures triage classified as
  `REAL_BUG`, `@mentions` are defused, and the agent is told never to include secrets. Still, read what a report
  contains, such as error messages, URLs and test data, before you make a private project's repository public.
- **Bash is restricted on both engines.** Agents can run only:
  - `npx playwright test`, `npx playwright install`, `npx cypress run`, `mvn`, `pytest`;
  - `git status`, `git diff`, `git log`;
  - `ls`, `cat` and `mkdir`.

  `curl`, `wget`, `git push`, `git config`, `env`, `printenv`, `nc` and `ssh` are explicitly denied.

  So is any command that contains `&`, `|`, `;`, a backtick, `$`, `>`, `<` or a line break, even inside quotes.
  This blocks chaining a denied command onto an allowed one (`ls && env`), substitution (`echo $(env)`), reading a
  secret through a variable (`ls $DEEPSEEK_API_KEY` prints the key in its error) and redirects. The denies win over
  every allow rule: Claude Code always lets deny rules win, and in OpenCode they come after the allows, where the
  last matching rule wins.
  - **Claude Code:** the list is in `settings/claude-settings.json`. `run-agent.sh` passes it with `--settings`,
    because in a `claude -p` run Claude Code ignores the allow rules of the project's `.claude/settings.json` (the
    folder is never trusted). The agents run with `--permission-mode dontAsk`, so anything not allowed is refused.
    Claude Code also checks each part of a compound command on its own.
  - **OpenCode:** it is merged into `opencode.json` as `permission.bash`, together with edit limits (the test
    directory, `results/` and `PR_BODY.md`) and `webfetch: deny`. The agent files only deny tools; an allow there
    would override all of this.
  - **Tested on the real engines.** `tests/engine-permissions/check.py` stages each engine as CI does and drives it
    with a fake model, so no API key is needed. The tests check that `ls && env`, `ls; env`, `ls | env`,
    `echo $(env)`, `ls` + line break + `env`, backticks, `$VAR`, redirects and a quoted `|` are refused without
    running. They also check that `npx playwright test x.spec.ts`, `git status` and writing `results/triage.json`
    still work, and that OpenCode refuses edits to application source. A file outside the repository must be
    refused without ending the run (see below). CI runs this on the engine versions the workflows install by
    default.
  - The test runners still execute code: a test file an agent writes can read the environment when it runs. Keep
    the engine key's spending capped, as above.
- **Agents stay inside the repository.** `AGENT-RULES.md` tells every agent that everything it needs is in the
  workspace, and never to list or read parent folders or other runs' folders.
  - **OpenCode** enforces this with `external_directory: deny`. It refuses its read, grep, glob, edit and write
    tools outside the repository, and shell commands such as `cat`, `cd` or `rm` with a path outside it. The agent
    gets an error and carries on. OpenCode's default is `ask`: `opencode run` rejects every request it would ask
    about, and in 1.19.5 a rejected request ends the run, so an agent that looked outside wrote no result. Its own
    folder for truncated tool output stays readable. `ls` isn't checked for paths.
  - **Claude Code** refuses `cat` outside the repository in `dontAsk` mode, and the agent carries on. Its Read,
    Grep and Glob tools aren't limited by path, apart from `/proc` (next point), because `run-agent.sh` allows
    them by name, so there the rule alone keeps an agent out of other folders.
- **The app's own output reaches the triage agent and the `test-results` artifact only redacted, and only when the
  caller opts in.** With `triage_app_logs` and `app_start_command`, after a failed run the test job keeps an excerpt
  of what the app printed, with every
  `APP_ENV` value of 4 characters or more and the usual forms of tokens, cookies and credentials replaced; the full
  log never leaves the runner. The redaction works by patterns, so a secret the app prints in a shape it doesn't
  know can pass: to everyone who can download the artifact, to the model provider, and into a defect issue if the
  triage agent quotes it in its reason. See [The app's output for triage](#the-apps-output-for-triage).
- **Agents never receive the app's secrets (`APP_ENV`) while they work.** No agent step gets them: only the
  workflow's test runs and the app's data reset do, masked in the logs (see [App secrets](#app-secrets-app_env)).
  In the `heal` and `generate` jobs, the test run comes after the healer or generator has finished. The agents do
  read the test results, so the app must not write the values into them.
- **A running process's environment is kept away from the agents while they work.** Any process can read
  `/proc/<pid>/environ` of another process of the same user, so an app started with `APP_ENV` would show its
  secrets to an agent. With `app_start_command` the workflows therefore start the app twice: without `APP_ENV` for
  the agents, and with it only for the test runs, which no agent step overlaps (`tests/run-tests.sh` checks the
  workflows for that); see [Starting the app in the workflow](#starting-the-app-in-the-workflow-app_start_command).
  As a second layer, both engines deny `/proc` on every route:
  - **Claude Code:** `Read(//proc/**)`, which covers the Read, Grep and Glob tools and the file commands Claude
    Code recognises in Bash (`cat`, `head`, `tail`, `sed`, `tee`), plus the Bash rules `*/proc/*` and `* /proc`
    for any command that names `/proc` (`ls /proc`, `less`, `grep`).
  - **OpenCode:** `read` and `glob` rules for `*/proc/*` (its read rules match the path relative to the
    project, hence the leading `*`) and the same Bash rules. Its grep and glob rules match the search pattern,
    not the path, so the path route of those tools stays with `external_directory: deny`.
  - `tests/engine-permissions/check.py` checks each route on both engines: the read, grep and glob tools on
    `/proc/self/environ`, `cat`, `head`, `tail`, `grep` and `less` on it, `ls /proc`, and a shell glob
    (`/pr*/self/environ`) that names `/proc` without writing it. The rules are a backstop: the two app phases
    are the protection.
- **The workspace is checked before the steps with `APP_ENV`.** Before the first step with `APP_ENV` after the
  agents, `scripts/check-workspace.sh` stops the job if any file in the workspace outside the test directory,
  `results/` and `PR_BODY.md` changed while they ran, git-ignored ones such as `node_modules/.bin` included; see
  [The workspace check before `APP_ENV`](#the-workspace-check-before-app_env). It sees only the workspace.
- **Known gap: the test run with `APP_ENV` shares the agents' runner.** In the `heal` and `generate` jobs it runs
  on the same runner as the agents, before a human review. So code an agent wrote or left behind could run
  alongside the secrets: a test it generated or changed (the tests run with `APP_ENV` by design), a tool it changed
  outside the workspace (Node.js in the tool cache, the Playwright browsers, `~/.npmrc`), a process it left
  running, or a variable it set for later steps through the runner's `GITHUB_ENV` file. The workspace check sees
  none of these. The fix is on the [backlog](BACKLOG.md): run the steps with `APP_ENV` in a separate job, on a
  fresh runner that gets only the reviewed test changes. Until then, treat `APP_ENV` like the model keys: use
  dedicated, low-value test secrets.
- **The browser server's tools that reach past the page are denied.** The agents may use the `browser` server's
  tools (`mcp__browser__*`), but not these three of `@playwright/mcp`:
  - `browser_run_code_unsafe` runs JavaScript in the server's Node.js process, which has the agent step's
    environment, the engine key included;
  - `browser_file_upload` and `browser_drop` read local files into the page.

  `settings/claude-settings.json` denies them as `mcp__browser__<tool>` and `settings/opencode-permissions.json` as
  `browser_<tool>`. `tests/engine-permissions/check.py` checks that both engines refuse them and still run
  `browser_snapshot` and `browser_evaluate`, and `tests/run-tests.sh` that no agent prompt names them. The server
  itself blocks `file:` URLs and confines file paths to the workspace and its output folder. Its other tools act on
  the page; `browser_evaluate` runs in the page, not in the server. Their `filename` options write the result
  (screenshot, snapshot, evaluation, console or network log) to a file inside the workspace.
- **Playwright's healer gets the same limits** (`healer: playwright`; see
  [Playwright's healer](#playwrights-healer-healer-playwright)). It may use only the tools its definition lists, and
  of its test MCP server only those. The server's other tools aren't offered, `browser_run_code_unsafe` among
  them, which would run code in the server's process. On OpenCode its `tools` map can't loosen the shared rules.
  `tests/engine-permissions/check.py` runs it on both engines against a stand-in server. It must be able to run
  `test_run` and `browser_snapshot`, and must not be offered the other tools or a shell. `/proc` must be refused
  on both engines, and on OpenCode so must application source and paths outside the workspace. Its `test_run`
  runs the tests in the server's process, with the agent step's environment, as `npx playwright test` does for the
  platform's healer.
- **Playwright's planner and generator get the same limits** (`generator: playwright`; see
  [Playwright's planner and generator](#playwrights-planner-and-generator-generator-playwright)), but none of the
  platform's rules. They may use only the tools their definitions list, and `browser_run_code_unsafe`, which the
  planner lists, is withheld. They have no shell and no write or edit tool of the engine. Their MCP tools write from
  the test server's process, past the engine's edit rules, so `scripts/playwright-agent-files.sh` fails the job if
  anything outside `test_dir` changed. `tests/engine-permissions/check.py` runs both on both engines: their own MCP
  tools run, `browser_run_code_unsafe`, `test_run`, a shell and a write tool aren't offered, `/proc` is refused, and
  the model gets Playwright's prompt without `AGENT-RULES.md` or the platform's planner or generator prompt.
- **Checkouts use `persist-credentials: false`**, so agents can't push with the workflow token. Only
  `create-pull-request` pushes, after the guardrails pass.
- **Third-party actions are pinned to a commit SHA.** `peter-evans/create-pull-request` is pinned to `5f6978f…`
  (`# v8.1.1`). GitHub's own `actions/*` use major tags.

## Notes

- `@playwright/mcp` drives the Google Chrome that GitHub-hosted Ubuntu runners include. Self-hosted runners
  need Chrome, `jq`, `python3`, GNU `timeout` (for OpenCode) and Actions Runner v2.327.1 or later (all actions
  used, including `create-pull-request@v8`, run on Node 24). Without passwordless `sudo` and apt, the Playwright
  browsers are installed without their system packages and must launch as they are.
- Pull requests opened with the default `GITHUB_TOKEN` don't trigger other workflows. Re-run CI on them
  manually, or switch the action to a GitHub App token.
- The artifact names `test-results`, `triage`, `auto-heal-results` and `defects` are fixed, so call
  `test-and-heal.yml` once per workflow run.
- To run an agent locally, check the platform out into `.agentic-qa/` of the repository under test. Take only the
  parts the workflows check out (see [Workflow protections](#workflow-protections)), so the agents can't read the
  eval's answer key. Then run these from the repository under test:
  1. `ENGINE=claude FRAMEWORK=playwright bash .agentic-qa/scripts/stage-agents.sh` (or `ENGINE=opencode`)
  2. `ENGINE=claude AGENT=triage PROMPT="Triage results/failures.json" MAX_TURNS=15 EXPECTED_OUTPUT=results/triage.json bash .agentic-qa/scripts/run-agent.sh`

## Development

- `bash tests/run-tests.sh` runs the fixture tests offline:
  - `anti-cheat.sh`: every `tests/anti-cheat/*.diff` is applied to `tests/anti-cheat/base/`; `pass-*` must pass and
    `fail-*` must report the rule named in its header;
  - `parse-report.sh`: the sample reports must produce their `*.expected.json`;
  - `write-summary.sh`: the same sample reports, an edge-case report and a triage file must produce the markdown in
    `tests/write-summary/*.expected.md`, and missing or broken input must still exit 0;
  - `fetch-spec.sh`: the Spec Kit folder must produce `003-feature.expected.md`;
  - `install-deps.sh` and `install-browsers.sh`, with stub `npx`, `curl`, `node`, `sudo` and `sleep`, and a
    runner's apt setup:
    - a failing command is retried 15 s and 45 s later and fails the step after 3 attempts;
    - a failing apt gets `apt-get update`, the same retries, and short apt timeouts that are removed afterwards;
    - unreachable mirrors skip apt at once; one answering mirror is enough;
    - after the retries, or with the mirrors down, the browsers are installed without their system packages. The
      job goes on when they launch, and fails with the apt error when they don't;
    - also the cache key, several browsers, other browsers refused, and nothing for Cypress;
    - no workflow, config, script or template installs browsers without naming them;
  - `stage-agents.sh`: staging is checked for both engines, including the tools each agent may use, that an
    OpenCode agent file allows nothing, and that the rules for shell metacharacters deny on both engines (in
    OpenCode, after every allow rule). Then `HEALER`, with a stand-in for the project's Playwright CLI
    (`tests/playwright-healer/fake_playwright.py`). Its `init-agents` writes what Playwright 1.65.0's writes, with
    stand-in prompts:
    - by default, and with `HEALER=platform`, the staging must be the platform's healer exactly as before, with
      Playwright never called;
    - with `HEALER=playwright`, for each engine, Playwright's healer must take the platform healer's place. No
      staged agent may hold the platform healer's prompt. `init-agents` must run with the engine's loop, in a
      temporary folder outside the repository that is gone afterwards. Playwright's MCP server must be staged
      alone, the provenance must be right, and the changes must be exactly the documented ones;
    - a failed `init-agents`, a missing healer, a healer tool of another server, no Playwright in the project,
      another framework and an unknown `HEALER` must fail and stage nothing;
    - `GENERATOR=platform` must stage exactly what the default stages. With `GENERATOR=playwright`, for each engine,
      Playwright's planner and generator must take the platform's place, and no staged agent may hold the
      platform's planner or generator prompt. The planner must lose `browser_run_code_unsafe`, they must get none
      of the platform's rules (on OpenCode an empty `AGENTS.md`, and `AGENT-RULES.md` at the end of the platform's
      agents' prompts), and the provenance must be right. A missing generator, a planner tool of another server, no
      Playwright, another framework and an unknown `GENERATOR` must fail and stage nothing;
  - `run-agent.sh`: the command lines are checked with stub `claude` / `opencode` executables, Playwright's agents'
    too (their listed MCP tools allowed by name, and for the planner and generator no `AGENT-RULES.md`);
  - `test-and-heal.yml`'s `healer` input: it must default to `platform` and be checked first. Unless it is
    `playwright`, the heal step must run the platform's healer with its task unchanged. Triage, the defect reports
    and the verdict must not depend on it;
  - `generate-tests.yml`'s `generator` input: it must default to `platform` and be checked first. Unless it is
    `playwright`, the planner and generator steps must run the platform's agents with their tasks unchanged.
    `playwright-agent-files.sh` must run before and after them only with `playwright`, and no other step may
    depend on the input;
  - `test-and-heal.yml`'s `heal_label` input (`heal-label-wiring`): it must be an optional string that defaults to
    `auto-heal`, and the test job must check it in its second step, byte by byte. The heal job must search for its
    open pull request by it and name no label itself, and give it to the pull request as its label and the start of
    its branch name. For a label other than `auto-heal`, right after "Check the platform checkout", it must check
    that the repository has the label, with its own token and never past a failure; no later step that opens,
    updates or comments on a pull request may run after a failure, and no other `run` block may name `gh label`.
    The pull-request step as a whole, but for its branch and its label, and the comment on an updated pull request
    must be as before the input; no other job may read the input, nor the test job's own keys. Four replays run the
    steps' own `run` blocks with a stand-in `gh`, which logs its arguments and answers from prepared files:
    - `heal-label-check`: `auto-heal`, `auto-heal-react`, `a`, `0-9` and 50 characters must pass; a capital letter,
      a leading hyphen, a space, `_`, `/`, `.` and 51 characters must stop the job with the message that names
      `heal_label`;
    - `heal-label-default-search`: without the setting (left out, empty, or `auto-heal` written out) no label step
      may run, and `gh` must get the one search it got before the input, word for word, and no label call;
    - `heal-label-own-search`: with a label of the caller's own, each label must find its own open pull request and
      not the other's, and none when only the other's is open;
    - `heal-label-exists`: the check must make one `gh label list` call, argument by argument, and pass when the
      list holds the label, in any case; when it doesn't, fail with an `::error::` that names the label and says
      how to create it, and when the list can't be read, with an `::error::` that names the label and says that
      the read failed; it must create no label, and after it fails only five known steps may run, none of which
      looks for, opens, updates or comments on a pull request;
  - `TEST_DIR` (`test-dir-wiring`): in both workflows, every job that holds a test run or an agent step must set
    `TEST_DIR` at job level to the caller's `test_dir`, else the framework's default, and no step of such a job may
    set another;
  - `playwright-agent-files.sh`: a seed test the agents' tools created must be removed, and one the project had
    must stay; a change outside the test directory since `record` must fail the check, and results/ and changes
    from before must not;
  - `check-workspace.sh`: every job of both workflows that runs agents and then steps with `APP_ENV` (`heal`,
    `generate`) is replayed in a scratch workspace, with its record and check steps as the workflow has them and a
    stub for each agent step. A file planted in `node_modules/.bin` must stop the job at the check, before any step
    with `APP_ENV`. So must a changed platform script, a changed check script, a record changed to match, a changed
    tracked file, `.git/config` and a retargeted symlink. The agents' own changes (the test directory, `results/`,
    `PR_BODY.md`, scratch paths, OpenCode's files) must reach the steps with `APP_ENV`, with the scratch files
    deleted. In both workflows the record must come before the first agent step, the check right after the agent
    steps, and no step with `APP_ENV` may run after a failed check. The script on its own: mode changes, removed
    files and symlinks count, `git status` doesn't, `TEST_DIR` can't widen the record, and the scratch paths'
    untracked files are deleted;
  - `load-app-env.sh`: each `tests/load-app-env/*.env` must load its `*.expected` or fail on the lines its header
    names; no value may be printed outside `::add-mask::`; and no agent step or job-wide env in the workflows may
    get `APP_ENV`;
  - the race-free assertions rule: `AGENT-RULES.md` and the generator and healer prompts of every framework must
    hold the rule "Assert on the result of this action, never on state left over from before it", with the
    framework's response wait (`page.waitForResponse`, `cy.intercept` + `cy.wait('@…')`, `WebDriverWait`), the
    status example and a bad and a good example; and the check must notice a prompt the rule was removed from;
  - the scenario-questions rule: `AGENT-RULES.md` and the planner prompts of every framework must hold the rule
    "For every requirement, plan the obvious case, then ask these questions and add a scenario for each that
    applies" with its five questions (other actors, after a change, every surface, unhappy path, non-functional
    rules) and the per-requirement listing of which produced a scenario; the planners also the plan's "Scenario
    questions per requirement" table and a bad and a good plan, the generator prompts the five questions; and the
    check must notice a prompt the rule was removed from;
  - the cleanup rule: `AGENT-RULES.md` and the generator and healer prompts of every framework must say that a
    test registers its cleanup immediately after creation, never relies on the end of the test body for it and
    never depends on counts, ordering or the first item of a shared list, with the framework's per-test teardown
    and a bad and a good example;
  - the known-behaviour rule: `AGENT-RULES.md` and the planner and generator prompts of every framework must say
    that tests assert the documented actual behaviour of a spec's known-behaviour section, not the ideal, and the
    planners must carry the plan's "Known behaviour from the spec" table; each check must notice a prompt the
    rule was removed from;
  - the locator-copies rule: `AGENT-RULES.md` and the healer prompts of every framework must say that when a
    locator must change because the app renamed something, the healer updates every copy of that locator in the
    test code (all page objects, components, fixtures and specs), not only the one in the failing test, and still
    changes locators only, never assertions; the check must notice the rule missing from any of those files;
  - `app-server.sh`, with `tests/app-server/app.py` as the app: a start must wait until the URL answers (a 401
    counts, a 404 doesn't) and leave the app running with the process it spawned; a command that exits, an app
    that never answers, a URL something already answers at, and a second start must fail, with the app's output;
    a stop must end the whole process group, wait until nothing answers, print the end of the log and delete it,
    do nothing without an app, and fail when something still answers; `APP_ENV` must reach the app through
    `load-app-env.sh --`, and `APP_ENV` itself must not. In the workflows, no agent step may run while an app
    started with `APP_ENV` is up, and every start must run only with `app_start_command` and have a stop that
    runs after a failure too. With `APP_SERVER_CLOCK=1` a start must also keep the clock file (the log's size, with
    the time, each time it grew) and the ready mark, and a stop must end the clock's loop and delete both; without
    it, neither may be written; `app-log.sh` must read the
    running stub app's start-up and requests with their times. Skipped on Windows;
  - `app-log.sh`: `tests/app-log/redaction.log`, with `redaction.env` as `APP_ENV`, must come out line by line as
    `redaction.expected`, with no `APP_ENV` value of 4 characters or more left anywhere: values as Go, Gson and .NET
    escape them in JSON, URL-encoded in upper or lower case or as `encodeURIComponent` leaves them, as XML entities,
    in base64 at any byte offset, and inside another secret (a cookie, a client id, a token); passwords in URLs,
    Authorization, Cookie, Set-Cookie and API-key headers in their usual shapes, Bearer credentials and Basic ones
    of letters only, JSON Web Tokens, tokens of known formats, PEM and PGP private keys on one line and over
    several, and the values of secret keys as `key=value`, `key: value`, `key => value`, `[key] => value`,
    `user[key]=value`, `<key>value</key>`, `--key value` and in JSON inside a JSON string. What triage needs must
    stay: numbers of token keys, a variable's name, `passed=12` and `author=Ada`, "token: expired", "Invalid
    credentials: user not found", HTTP statuses, errors and stack traces. An unfinished last line and a line over
    64 KB must be left out, and long lines must take linear time.
    The excerpt must keep the start-up and, for Playwright, the lines from each failed attempt's time (from its
    `error-context.md` and the test's time), for Cypress those from a failing suite's time, and for Selenium the
    whole run, saying why; it must keep within its limits the problems with their stack traces, the first and last
    lines, drop ANSI colours and progress redraws, cut a long line after the redaction, write nothing without a log,
    remove an older excerpt, and say when the app printed nothing. In the workflow, `triage_app_logs` must be an
    optional boolean, false by default. Only the test job may run `app-log.sh`, right after the test run and before
    the stop, only after a failed run with `triage_app_logs` and `app_start_command`, never failing the job, and
    only its start may keep the clock, with `triage_app_logs`. The triage step's own `run` block, replayed, must add
    the note that names the file only then and with a file that isn't empty, and `triage.md` and `AGENT-RULES.md`
    must not mention it;
  - `report-defects.sh`: `prepare` must produce `defect-candidates.expected.json`, and fingerprints must match
    their definition, stay the same when timings, ids and line numbers change, and change with the error;
    `publish` runs against a stub `gh` (new issues, a comment on an open issue, failed `gh` calls, missing and
    stray reports) and must always exit 0;
  - `evals/triage/run-eval.py`: `--check` must accept the cases and reject a workspace file that gives an answer
    away. Runs with a stub engine must report the expected scores, with the accuracy's 95% range (Wilson's
    interval), an Accepted count beside it, and each case's agreement, mark a run that reads the answer key as
    invalid, and say why an agent wrote no `triage.json`. `eval-triage.yml` must run 5 repeats by default.
    `--check` must refuse an `also_accepted` label that isn't safer than the expected one (`SELECTOR_DRIFT` never
    is), a list that isn't labels, and one without its reason, and accept a safer one. Each run must get its own
    folder, and a case's runs must not overlap. Each case's `error-context.md` files must be built as Playwright
    writes them, in the folder Playwright names, and only with `--snapshots`. A case's app log must reach its
    workspace as `results/app-log.txt`, with the sentence the triage step adds to the prompt, only with `--app-logs`;
    an app log that gives an answer away, and a triage step that no longer adds that sentence as the eval expects,
    must be refused. On a scratch clone, hide mode must delete all of `evals/` and the rest of the answer key
    before the agent looks for it, and must keep a `.git` that holds uncommitted work;
  - `check-triage.sh`: a triage file that classifies the failures must pass; nothing to triage, or a triage file
    that is missing, empty, broken or classifies none of the failures, must fail with its reason;
  - `locator-check.sh` (`tests/locator-check/`), each on a git history of healed tests, a failing run and recorded
    probe output:
    - a changed name, and a button that became a link, must be ❌ and make a draft;
    - a test ID, and a label without a snapshot, must be ❓ without a draft;
    - a strict-mode fix to the same link, and a page object whose locator spans lines, must be ✅;
    - a rename on `locator_renames` must pass, and be logged;
    - a page object's container and a `const` scope that the tests only chain `getByRole` on must show their
      element after;
    - a locator that a test counts and that matched two elements at once must be ⚠️ ambiguous, without a draft or
      the strict-mode error, and a mismatch must still make the draft;
    - Cypress must be skipped;
    - with the record of the green run before the drift (written by `record` from recorded probe output and an
      `APP_ENV`): a CSS rename that keeps the element, a test ID, an XPath and names whose test data changed (an
      epoch timestamp, an ISO date and a time, a 6-digit id and an ISO date-time) must be ✅; names that differ in a
      short number (`Page 2` → `Page 3`, `3 comments` → `4 comments`, a 5-digit ticket, a user's counter next to a
      timestamp) and a CSS locator healed to a look-alike button must be ❌ with a draft; containers ❓, and two
      elements at once the same two ✅; a missing record, and one from outside the history, older than 30 days or of other tests,
      must leave the locator ❓ and the section must say why;
    - the record must hold role, name and count per locator and test only: no snapshot, no container's content, no
      `APP_ENV` value, names clipped; `probe`, `record` and `history` must give their outputs on their own.

    The probe's hook is checked with a stand-in `@playwright/test`: actions are probed before they run and assertions
    after, a container through the locators chained on it, two elements at once as a count and snapshots, and none
    without waiting; in record mode every locator and the ones it was built on, waiting at most 2 seconds before an
    action;
  - the platform checkout (`tests/platform-checkout/check.py`): each sparse checkout in the workflows, built with
    git as `actions/checkout` builds it, must leave out `evals/`, `tests/`, `BACKLOG.md`, `README.md` and
    `.github/`, and must hold every platform path the job's steps, scripts and agents name. The scripts must run
    from it, and `check-platform-checkout.sh` must fail a full checkout;
  - agent permissions (`tests/engine-permissions/`): the real `claude` and `opencode`, staged as in CI and driven
    by a fake model, must refuse chained, substituted, expanded and redirected commands, and must still run the
    test command. They must refuse a file outside the repository, and `/proc` on every route (the read, grep and
    glob tools; `cat`, `head`, `tail`, `grep`, `less` and `ls` on `/proc`, also through a shell glob), and the
    agent must then still write its result; see [Security](#security). Playwright's healer, staged with
    `HEALER=playwright` and a stand-in test MCP server, must be able to use the tools it lists, and only those, and
    must hit the same refusals. With a stand-in `browser` server, the platform's agents must be refused
    `browser_run_code_unsafe`, `browser_file_upload` and `browser_drop`, and still run `browser_snapshot` and
    `browser_evaluate`. `TEST_DIR`, which the engine gets as the workflows' jobs set it, must reach a test run an
    agent starts: `npx playwright test` through the shell tool, and `test_run`, `planner_setup_page` and
    `generator_write_test` of Playwright's test server, must show it. Skipped for an engine that isn't installed,
    unless `REQUIRE_ENGINES=1`.
- `.github/workflows/ci.yml` runs on every push and pull request:
  - `shellcheck` on the scripts;
  - `actionlint` on the workflows;
  - validation of the framework JSON, `settings/*.json`, `AGENT-RULES.md` and the agents' front matter;
  - the fixture tests, with Claude Code and OpenCode installed at the versions the workflows use by default, so
    the permission tests always run there;
  - the locator check end to end (`tests/locator-probe/run.sh`). A TypeScript Playwright project like the
    consumers' (its own fixtures, a page object, `expect` assertions) first runs its tests before healing on the
    page before the app's changes, with the probe in record mode, and must pass and leave a record; then its healed
    tests, with the probe preloaded. Without the record the PR section must show one match, two mismatches, one
    ambiguous and nine unknown; with it six matches (a test ID, an XPath, the two counted elements, a CSS rename,
    an epoch timestamp that changed), three mismatches (also a CSS locator healed to a look-alike) and four
    unknown;
  - Playwright's healer with the real Playwright (`tests/playwright-healer/run.sh`). `stage-agents.sh` stages the
    healer that `playwright init-agents` writes for each engine, and both engines' healers must get the same MCP
    tools. The staged test MCP server must offer every one of them and run the healer's loop headless in Chromium:
    `test_run` reports the drifted test, and `test_debug` pauses on its error with a page snapshot. Then the planner
    and generator: staged for each engine without `browser_run_code_unsafe` or the platform's rules, and between
    `playwright-agent-files.sh record` and `check`, their tools must create the seed test, save the plan to
    `results/plan.md`, write a test into `tests/` and refuse one outside `testDir`; the check must then remove the
    seed test, and fail once a plan sits in `specs/`.
- `.github/workflows/browser-install.yml` runs the Playwright browser install with apt down on a real runner. It
  runs when `scripts/install-browsers.sh`, `scripts/install-deps.sh`, `frameworks/*.json` or a workflow changes,
  and on demand (see [Installs and browsers](#installs-and-browsers)).
- Planned work and the plan for evaluating the platform are in [`BACKLOG.md`](BACKLOG.md).
- [`evals/README.md`](evals/README.md) describes the offline triage eval. The manual `eval-triage.yml` workflow
  runs it; `ci.yml` only checks it, without calling a model API.

## License

[MIT](LICENSE)
