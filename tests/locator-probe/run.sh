#!/usr/bin/env bash
# run.sh — the locator check end to end with a real Playwright and Chromium, on a TypeScript project like the
# consumers' (its own test.extend fixtures, a page object, assertions with expect).
#
#   1. A git repository with the tests before healing (base/), committed; then the healed tests (project/).
#   2. scripts/locator-check.sh targets lists the changed locators.
#   3. The healed tests run with the probe preloaded (NODE_OPTIONS=--require), which must record the element of
#      every changed locator: also a page object's container and a `const` scope that the tests only chain
#      getByRole on, the two elements of a locator a test counts, and none for one a test expects to match nothing.
#   4. scripts/locator-check.sh report compares them with the failing run (failing/): the PR section must show one
#      match, two mismatches (another button; a button that became a link), one ambiguous (the counted locator) and
#      five unknown (a test ID; a label the page no longer has; and three CSS locators, which show their element
#      after), and the pull request must be a draft.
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

mkdir -p "$repo" "$check"
cp -R "$here/project/." "$repo/"
cp -R "$here/base/." "$repo/"
git -C "$repo" init -q
git -C "$repo" config core.autocrlf false
git -C "$repo" add -A
git -C "$repo" -c user.email=ci@example.com -c user.name=ci -c commit.gpgsign=false commit -qm "tests before healing"
base="$(git -C "$repo" rev-parse HEAD)"
cp -R "$here/project/tests/." "$repo/tests/"
cp -R "$here/failing" "$check/before"

(cd "$repo" && npm install --no-audit --no-fund --loglevel=error)
if [ -n "${CI:-}" ]; then  # with the system packages, retried; Chromium must launch (scripts/install-browsers.sh)
  (cd "$repo" && FRAMEWORK=playwright BROWSERS=chromium PLATFORM_DIR="$root" bash "$root/scripts/install-browsers.sh" install)
else
  (cd "$repo" && npx playwright install chromium)
fi

export FRAMEWORK=playwright TEST_DIR=tests BASE_SHA="$base" PLATFORM_DIR="$root" LOCATOR_CHECK_DIR="$check"
(cd "$repo" && GITHUB_OUTPUT="$work/targets.out" bash "$root/scripts/locator-check.sh" targets)
probe="$(sed -n 's/^probe=//p' "$work/targets.out")"
[ -n "$probe" ] || fail "locator-check.sh targets gave no probe"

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
sys.exit(1 if missing or problems or len(targets) != 9 else 0)
PY

printf 'Body written by the pr-writer.\n' > "$repo/PR_BODY.md"
(cd "$repo" && GITHUB_OUTPUT="$work/report.out" bash "$root/scripts/locator-check.sh" report)
grep -qx "draft=true" "$work/report.out" || fail "the pull request must be a draft"
grep -qx "mismatches=2" "$work/report.out" || fail "expected 2 mismatches"
grep -qx "unknown=5" "$work/report.out" || fail "expected 5 unknown"
grep -qx "ambiguous=1" "$work/report.out" || fail "expected 1 ambiguous"
while IFS= read -r line; do
  grep -qF -- "$line" "$repo/PR_BODY.md" || fail "the PR section lacks: $line"
done <<'LINES'
link "Settings" → link "Settings". Same role and accessible name.
unknown → button "Sign in". The old locator is a test ID
unknown → textbox "Display name". The failing page has no element the old locator matches
button "Delete" → button "Cancel". The accessible name differs.
button "Checkout" → link "Checkout". The role differs.
- ❓ `tests/pages/AccountPage.ts:10` `locator('.order-box')` → `locator('.order-summary')`: unknown → generic (no name). The old locator is a CSS selector, which a page snapshot can't show.
- ❓ `tests/account.spec.ts:30` `locator('.user-card')` → `locator('.profile-card')`: unknown → generic (no name). The old locator is a CSS selector, which a page snapshot can't show.
- ⚠️ `tests/account.spec.ts:37` `locator('.tag')` → `locator('.tag-chip')`: unknown → 2 elements: listitem "alpha" / listitem "beta". The old locator is a CSS selector, which a page snapshot can't show. The new locator matched 2 elements at once where the verification run used it, so the check can't tell which one a test means.
- ❓ `tests/account.spec.ts:38` `locator('nav .tag')` → `locator('nav .tag-chip')`: unknown → unknown. The old locator is a CSS selector, which a page snapshot can't show. The new locator matched no element where the verification run used it.
LINES
if grep -qiF "strict mode violation" "$repo/PR_BODY.md"; then fail "a locator that matches several elements must be ambiguous, not an error"; fi
if grep -qF "didn't act on the new locator" "$repo/PR_BODY.md"; then fail "every changed locator was used, directly or through a locator built on it"; fi
echo "locator probe: ok"
