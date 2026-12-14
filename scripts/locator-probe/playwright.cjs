'use strict';
/*
 * locator-probe/playwright.cjs — records what each healed locator points to in the heal job's verification run, for
 * scripts/locator-check.sh. Loaded with NODE_OPTIONS=--require; it does nothing unless LOCATOR_PROBE_TARGETS (a JSON
 * list of locators, as Playwright's locator.toString() prints them) and LOCATOR_PROBE_OUT (a file) are set.
 *
 * It gives the test files a `test` from @playwright/test whose `page` fixture wraps Playwright's Locator actions and
 * assertions, and the Locator methods that build one locator on another (locator(), getByRole(), filter(), ...). When
 * a test uses a locator that is a target, ends with one (a locator chained on another), or was built on one (a page
 * object's container or a `const` scope, with `.getByRole(...)` called on it later), it appends
 * {target, locator, test, file, ...} to LOCATOR_PROBE_OUT with the target's element:
 *   snapshot          locator.ariaSnapshot(), the element's role and accessible name, when the target matches one
 *                     element;
 *   count, snapshots  when it matches several at once, as in a test that counts them: how many, and the first few;
 *   count: 0          when it matches none after an assertion, as toHaveCount(0) checks;
 *   error             when it can't be read.
 * `via` is the locator the test used, when that was built on the target. Each target is recorded once per test, or
 * twice when the first record has no element and a later use finds one. Actions are probed before they run, while
 * their element is there; assertions after, on the state they checked, so the probe never waits for a locator that
 * matches nothing by design. It only reads the page. It leaves out the checks that don't wait, such as isVisible(),
 * so a test runs as before; an error is recorded instead of thrown.
 */
const fs = require('fs');
const Module = require('module');

const TIMEOUT = 5000;
const LISTED = 5;  // elements snapshotted when a target matches several
// Locator methods that wait for their element anyway, and _expect, which every expect(locator) assertion calls.
const WAITING = ['click', 'dblclick', 'tap', 'hover', 'focus', 'blur', 'fill', 'clear', 'press', 'pressSequentially',
  'type', 'check', 'uncheck', 'setChecked', 'selectOption', 'selectText', 'setInputFiles', 'dragTo', 'dispatchEvent',
  'scrollIntoViewIfNeeded', 'screenshot', 'textContent', 'innerText', 'innerHTML', 'inputValue', 'getAttribute',
  'evaluate', 'waitFor', '_expect'];
// Locator methods that build a locator on this one, which becomes the new locator's parent.
const BUILDERS = ['locator', 'getByRole', 'getByText', 'getByLabel', 'getByPlaceholder', 'getByAltText', 'getByTitle',
  'getByTestId', 'filter', 'first', 'last', 'nth', 'and', 'or', 'describe', 'visible'];

function readTargets() {
  try {
    if (!process.env.LOCATOR_PROBE_TARGETS || !process.env.LOCATOR_PROBE_OUT)
      return [];
    const list = JSON.parse(fs.readFileSync(process.env.LOCATOR_PROBE_TARGETS, 'utf8'));
    return Array.isArray(list) ? list.filter(item => typeof item === 'string' && item) : [];
  } catch (error) {
    return [];
  }
}

const targets = readTargets();
if (targets.length)
  install(process.env.LOCATOR_PROBE_OUT);

function firstLine(error) {
  return String((error && error.message) || error).split('\n')[0];
}

function printed(locator) {
  try {
    return String(locator);
  } catch (error) {
    return '';
  }
}

// The element of a locator: one, several (which Playwright's strict mode won't snapshot as one), or none. Before an
// action, a locator that matches nothing yet is waited for, as the action itself would.
async function read(locator, before) {
  let count = await locator.count();
  if (count === 1 || (count === 0 && before)) {
    try {
      return { snapshot: await locator.ariaSnapshot({ timeout: TIMEOUT }) };
    } catch (error) {
      const message = firstLine(error);
      if (!/strict mode violation/i.test(message))
        return { error: message };
      const stated = /resolved to (\d+) elements/i.exec(message);  // as many as when the snapshot was refused
      count = Math.max(stated ? Number(stated[1]) : await locator.count(), 2);
    }
  }
  if (count < 2)
    return { count: 0 };
  const snapshots = [];
  for (let i = 0; i < Math.min(count, LISTED); i++)
    snapshots.push(await locator.nth(i).ariaSnapshot({ timeout: 1000 }).catch(() => ''));
  return { count, snapshots };
}

function install(out) {
  const parents = new WeakMap();  // locator -> the locator it was built on
  const recorded = new Map();     // file, test and locator -> 'element' once an element is recorded, else 'empty'
                                  // (or 'busy' while it is read)
  const copies = new WeakMap();
  let current = { test: '', file: '' };
  let patched = false;

  // The used locator and every locator it was built on, nearest first: each that is a target gets recorded.
  async function probe(used, before) {
    const via = printed(used);
    for (let node = used, depth = 0; node && depth < 50; node = parents.get(node), depth++) {
      const locator = node === used ? via : printed(node);
      const target = locator && targets.find(item => locator === item || locator.endsWith('.' + item));
      const key = `${current.file}\n${current.test}\n${locator}`;
      const previous = recorded.get(key);
      if (!target || previous === 'element' || previous === 'busy')
        continue;
      recorded.set(key, 'busy');  // a use running at the same time doesn't record it again
      const record = { target, locator, test: current.test, file: current.file };
      if (node !== used)
        record.via = via;
      try {
        Object.assign(record, await read(node, before));
      } catch (error) {
        record.error = firstLine(error);
      }
      const element = Boolean(record.snapshot) || record.count > 1;
      recorded.set(key, element ? 'element' : 'empty');
      if (!element && previous === 'empty')
        continue;  // still no element: the first record says so already
      try {
        fs.appendFileSync(out, JSON.stringify(record) + '\n');
      } catch (error) {
        // nowhere to record it: the check reports this locator as unknown
      }
    }
  }

  function patch(page) {
    if (patched)
      return;
    patched = true;
    const proto = Object.getPrototypeOf(page.locator('html'));
    for (const name of BUILDERS) {
      const original = proto[name];
      if (typeof original !== 'function')
        continue;
      proto[name] = function(...args) {
        const built = original.apply(this, args);
        if (built && typeof built === 'object' && built !== this)
          parents.set(built, this);
        return built;
      };
    }
    for (const name of WAITING) {
      const original = proto[name];
      if (typeof original !== 'function')
        continue;
      proto[name] = name === '_expect'
        ? async function(...args) {
          try {
            return await original.apply(this, args);
          } finally {
            await probe(this, false).catch(() => {});
          }
        }
        : function(...args) {
          return probe(this, true).catch(() => {}).then(() => original.apply(this, args));
        };
    }
  }

  // @playwright/test exports its `test` function itself, with every export also a property of it (test.test === test,
  // test.expect, test.defineConfig, ...). The copy is then the extended test, which keeps its own describe, extend,
  // use and so on, plus the other exports. A module that exports a plain object gets a plain object.
  function withProbe(exported) {
    const base = exported && exported.test;
    if (!base || typeof base.extend !== 'function')
      return exported;
    if (copies.has(exported))
      return copies.get(exported);
    const test = base.extend({
      page: async ({ page }, use, testInfo) => {
        try {
          patch(page);
          current = { test: testInfo.titlePath.slice(1).join(' > '), file: testInfo.file };
        } catch (error) {
          // never stop a test
        }
        await use(page);
      },
    });
    const copy = exported === base ? test : {};
    for (const key of Object.keys(exported)) {
      if (!(key in copy))
        copy[key] = exported[key];
    }
    copy.test = test;
    if (exported.default === base)
      copy.default = test;
    if (exported.__esModule)
      Object.defineProperty(copy, '__esModule', { value: true });
    copies.set(exported, copy);
    copies.set(copy, copy);
    return copy;
  }

  const load = Module._load;
  Module._load = function(request) {
    const exported = load.apply(this, arguments);
    if (request !== '@playwright/test' && request !== 'playwright/test')
      return exported;
    try {
      return withProbe(exported);
    } catch (error) {
      return exported;
    }
  };
}
