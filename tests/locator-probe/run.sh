#!/usr/bin/env bash
# run.sh — the locator check end to end with a real Playwright and Chromium, on a TypeScript project like the
# consumers' (its own test.extend fixtures, a page object, assertions with expect).
#
#   1. A git repository with the tests before healing (base/), committed: the green commit. They run against the page
#      before the app's changes (ACCOUNT_PAGE=before) with the probe preloaded in record mode, and must pass;
#      scripts/locator-check.sh record writes the record of that green run, which must hold the role, name and count
#      of every locator they used (also XPath as Playwright prints it, and two elements at once), nothing else.
#   2. A commit for the app's changes; then the healed tests (project/), and scripts/locator-check.sh targets lists
#      the changed locators.
#   3. The healed tests run with the probe preloaded (NODE_OPTIONS=--require), which must record the element of
#      every changed locator: also a page object's container and a `const` scope that the tests only chain
#      getByRole on, the two elements of a locator a test counts, and none for one a test expects to match nothing.
#   4. scripts/locator-check.sh report compares them with the failing run (failing/), first without the record:
#      one match, two mismatches (another button; a button that became a link), one ambiguous (the counted locator)
#      and nine unknown (a test ID, a label the page no longer has, six CSS locators and an XPath, which show their
#      element after); then with it: the test ID, the XPath, the two counted elements, a CSS rename and a name whose
#      timestamp changed match, a CSS locator healed to a look-alike button is a third mismatch, and the two
#      containers, the label and the locator that matched nothing stay unknown. The pull request is a draft both
#      times.
#
# Needs network access: npm installs @playwright/test (package.json) and Playwright downloads Chromium, with its
# system dependencies when CI is set (scripts/install-browsers.sh, which retries apt and can go on without them).
# ci.yml runs it; locally: bash tests/locator-probe/run.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
repo="$work/repo"
check="$work/check"
fail() { echo "FAIL: $1" >&2; exit 1; }
commit() { git -C "$repo" -c user.email=ci@example.com -c user.name=ci -c commit.gpgsign=false commit -q "$@"; }

mkdir -p "$repo" "$check"
cp -R "$here/project/." "$repo/"
cp -R "$here/base/." "$repo/"
git -C "$repo" init -q
git -C "$repo" config core.autocrlf false
git -C "$repo" add -A
commit -m "tests before healing"
green="$(git -C "$repo" rev-parse HEAD)"
cp -R "$here/failing" "$check/before"

(cd "$repo" && npm install --no-audit --no-fund --loglevel=error)
if [ -n "${CI:-}" ]; then  # with the system packages, retried; Chromium must launch (scripts/install-browsers.sh)
  (cd "$repo" && FRAMEWORK=playwright BROWSERS=chromium PLATFORM_DIR="$root" bash "$root/scripts/install-browsers.sh" install)
else
  (cd "$repo" && npx playwright install chromium)
fi

export FRAMEWORK=playwright TEST_DIR=tests PLATFORM_DIR="$root" LOCATOR_CHECK_DIR="$check" \
  LOCATOR_RECORD="$work/record/locator-record.json"

# 1. The green run before the app's changes, with the probe in record mode.
(cd "$repo" && GITHUB_OUTPUT="$work/probe.out" bash "$root/scripts/locator-check.sh" probe)
probe="$(sed -n 's/^probe=//p' "$work/probe.out")"
[ -n "$probe" ] || fail "locator-check.sh probe gave no probe"
if command -v cygpath > /dev/null 2>&1; then probe="$(cygpath -m "$probe")"; fi  # Git Bash: for Windows node
echo "Running the tests before healing on the page before the app's changes, with the probe in record mode"
(cd "$repo" && ACCOUNT_PAGE=before NODE_OPTIONS="--require $probe" LOCATOR_PROBE_MODE=record \
  LOCATOR_PROBE_OUT="$check/record.jsonl" npx playwright test) || fail "the tests before healing must pass there"
(cd "$repo" && COMMIT_SHA="$green" GITHUB_OUTPUT="$work/record.out" bash "$root/scripts/locator-check.sh" record)
grep -qx "key=agentic-qa-locator-record-v1-playwright-tests-$green" "$work/record.out" || fail "the record's cache key"
echo "The record:"
cat "$LOCATOR_RECORD"
python3 - "$LOCATOR_RECORD" <<'PY' || fail "the record doesn't hold what the green run's tests used"
import json
import sys

text = open(sys.argv[1], encoding="utf-8").read()
record = json.loads(text)
tests = record["tests"]
found = {locator: [(tests[e["test"]], {k: v for k, v in e.items() if k != "test"}) for e in entries]
         for locator, entries in record["locators"].items()}
problems = [f"the record holds {word!r}" for word in ("snapshot", "Tester of things", "level=", "/url") if word in text]
expect = {
    "getByTestId('login-btn')": {"count": 1, "role": "button", "name": "Sign in"},
    "locator('.order-box')": {"count": 1, "role": "generic", "name": ""},
    "locator('.btn-archive')": {"count": 1, "role": "button", "name": "Archive"},
    "locator('//button[@name=\"save\"]')": {"count": 1, "role": "button", "name": "Save"},  # Playwright drops xpath=
    "locator('.tag-list').locator('.tag')": {"count": 2, "elements": [{"role": "listitem", "name": "alpha"},
                                                                      {"role": "listitem", "name": "beta"}]},
    "locator('nav .tag')": {"count": 0},
}
for locator, element in expect.items():
    if [entry for _, entry in found.get(locator, [])] != [element]:
        problems.append(f"{locator}: {found.get(locator)}, expected {element}")
if ["chromium", "tests/account.spec.ts", "signs in"] not in tests:
    problems.append(f"tests: {tests}")
print("\n".join(problems) or f"the record holds {len(found)} locators in {len(tests)} tests")
sys.exit(1 if problems else 0)
PY

# 2. The app's changes, and the healed tests.
commit --allow-empty -m "the app renames its classes, test IDs and labels"
export BASE_SHA
BASE_SHA="$(git -C "$repo" rev-parse HEAD)"
cp -R "$here/project/tests/." "$repo/tests/"
(cd "$repo" && GITHUB_OUTPUT="$work/targets.out" bash "$root/scripts/locator-check.sh" targets)
probe="$(sed -n 's/^probe=//p' "$work/targets.out")"
[ -n "$probe" ] || fail "locator-check.sh targets gave no probe"
if command -v cygpath > /dev/null 2>&1; then probe="$(cygpath -m "$probe")"; fi

# 3. The verification run.
echo "Running the healed tests with the probe ($probe)"
(cd "$repo" && NODE_OPTIONS="--require $probe" LOCATOR_PROBE_TARGETS="$check/probe-targets.json" \
  LOCATOR_PROBE_OUT="$check/after.jsonl" npx playwright test)
echo "The probe recorded:"
cat "$check/after.jsonl"
python3 - "$check/probe-targets.json" "$check/after.jsonl" <<'PY' || fail "the probe didn't record every changed locator"
import json
import sys

targets = json.load(open(sys.argv[1], encoding="utf-8"))
records = [json.loads(line) for line in open(sys.argv[2], encoding="utf-8") if line.strip()]
recorded = {r["target"] for r in records if r.get("snapshot") or "count" in r}
missing = [t for t in targets if t not in recorded]
print("\n".join(f"not recorded: {t}" for t in missing) or f"all {len(targets)} changed locators recorded")
problems = []
by_target = {r["target"]: r for r in records}
# A page object's container and a const scope, each used only through a getByRole chained on it: its own element.
for scope, used in (("locator('.order-summary')", "getByRole('button', { name: 'Pay now' })"),
                    ("locator('.profile-card')", "getByRole('heading', { name: 'Ada' })")):
    record = by_target.get(scope, {})
    if not (record.get("snapshot") and record.get("locator") == scope and record.get("via") == f"{scope}.{used}"):
        problems.append(f"{scope} through {used}: {record}")
# A locator the test counts matches two elements at once: their count and snapshots, not a strict-mode error.
record = by_target.get("locator('.tag-chip')", {})
if record.get("count") != 2 or len(record.get("snapshots") or []) != 2 or "error" in record:
    problems.append(f"the counted chips: {record}")
# A locator a test expects to match nothing: none, read after the assertion, without waiting for an element.
record = by_target.get("locator('nav .tag-chip')", {})
if record.get("count") != 0 or "error" in record or "snapshot" in record:
    problems.append(f"no chips in the nav: {record}")
print("\n".join(problems))
sys.exit(1 if missing or problems or len(targets) != 13 else 0)
PY

# 4. The report, first without the record, then with it.
report() {  # report <name> <draft> <mismatches> <unknown> <ambiguous>, then the lines its section must have on stdin
  local name="$1" line
  printf 'Body written by the pr-writer.\n' > "$repo/PR_BODY.md"
  (cd "$repo" && GITHUB_OUTPUT="$work/$name.out" bash "$root/scripts/locator-check.sh" report)
  cp "$repo/PR_BODY.md" "$work/$name.md"
  grep -qx "draft=$2" "$work/$name.out" || fail "$name: the pull request must be draft=$2"
  grep -qx "mismatches=$3" "$work/$name.out" || fail "$name: expected $3 mismatches"
  grep -qx "unknown=$4" "$work/$name.out" || fail "$name: expected $4 unknown"
  grep -qx "ambiguous=$5" "$work/$name.out" || fail "$name: expected $5 ambiguous"
  while IFS= read -r line; do
    grep -qF -- "$line" "$work/$name.md" || fail "$name: the PR section lacks: $line"
  done
  if grep -qiF "strict mode violation" "$work/$name.md"; then fail "$name: several elements must be ambiguous, not an error"; fi
  if grep -qF "didn't act on the new locator" "$work/$name.md"; then fail "$name: every changed locator was used"; fi
}
mv "$LOCATOR_RECORD" "$work/record.json"
report without-record true 2 9 1 <<'LINES'
link "Settings" → link "Settings". Same role and accessible name.
unknown → button "Sign in". The old locator is a test ID
unknown → textbox "Display name". The failing page has no element the old locator matches
button "Delete" → button "Cancel". The accessible name differs.
button "Checkout" → link "Checkout". The role differs.
- ❓ `tests/pages/AccountPage.ts:10` `locator('.order-box')` → `locator('.order-summary')`: unknown → generic (no name). The old locator is a CSS selector, which a page snapshot can't show.
- ❓ `tests/account.spec.ts:30` `locator('.user-card')` → `locator('.profile-card')`: unknown → generic (no name). The old locator is a CSS selector, which a page snapshot can't show.
- ⚠️ `tests/account.spec.ts:37` `locator('.tag')` → `locator('.tag-chip')`: unknown → 2 elements: listitem "alpha" / listitem "beta". The old locator is a CSS selector, which a page snapshot can't show. The new locator matched 2 elements at once where the verification run used it, so the check can't tell which one a test means.
- ❓ `tests/account.spec.ts:38` `locator('nav .tag')` → `locator('nav .tag-chip')`: unknown → unknown. The old locator is a CSS selector, which a page snapshot can't show. The new locator matched no element where the verification run used it.
- ❓ `tests/account.spec.ts:53` `locator('xpath=//button[@name="save"]')` → `locator('//button[@name="save-draft"]')`: unknown → button "Save". The old locator is an XPath, which a page snapshot can't show.
but no record of a green run was found.
LINES
mv "$work/record.json" "$LOCATOR_RECORD"
report with-record true 3 4 0 <<LINES
- ✅ \`tests/account.spec.ts:9\` \`getByTestId('login-btn')\` → \`getByTestId('sign-in-button')\`: button "Sign in" → button "Sign in". Same role and accessible name as in the green run.
unknown → textbox "Display name". The failing page has no element the old locator matches
button "Delete" → button "Cancel". The accessible name differs.
button "Checkout" → link "Checkout". The role differs.
- ❓ \`tests/pages/AccountPage.ts:10\` \`locator('.order-box')\` → \`locator('.order-summary')\`: generic (no name) → generic (no name). Before and after are elements without a role or accessible name, such as layout containers, which role and name can't tell apart.
- ❓ \`tests/account.spec.ts:30\` \`locator('.user-card')\` → \`locator('.profile-card')\`: generic (no name) → generic (no name). Before and after
- ✅ \`tests/account.spec.ts:37\` \`locator('.tag')\` → \`locator('.tag-chip')\`: 2 elements: listitem "alpha" / listitem "beta" → 2 elements: listitem "alpha" / listitem "beta". The new locator matched the same 2 elements at once as the old one in the green run.
- ❓ \`tests/account.spec.ts:38\` \`locator('nav .tag')\` → \`locator('nav .tag-chip')\`: no element → unknown. Neither the old locator in the green run nor the new one in the verification run matched an element
- ✅ \`tests/account.spec.ts:43\` \`locator('.btn-remove')\` → \`locator('.btn-delete-draft')\`: button "Remove draft" → button "Remove draft". Same role and accessible name as in the green run.
- ❌ \`tests/account.spec.ts:48\` \`locator('.btn-archive')\` → \`locator('.btn-outline')\`: button "Archive" → button "Discard". The accessible name differs from the green run's.
- ✅ \`tests/account.spec.ts:53\` \`locator('xpath=//button[@name="save"]')\` → \`locator('//button[@name="save-draft"]')\`: button "Save" → button "Save". Same role and accessible name as in the green run.
Same role, and the same accessible name as in the green run apart from its numbers, which test data such as a timestamp changes from run to run.
from the record of \`${green:0:7}\`, 1 commit back, less than a day old.
LINES
echo "locator probe: ok"
