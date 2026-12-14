import { test as base, expect } from '@playwright/test';

// The account page after the app's changes, which the healed tests run against.
const ACCOUNT = `
<header><a href="#home">Home</a> <a href="#settings">Settings</a></header>
<nav><a href="#settings">Settings</a></nav>
<main>
  <h1>Account</h1>
  <label>Display name <input name="display"></label>
  <button data-testid="sign-in-button">Sign in</button>
  <button>Cancel</button>
  <a href="#checkout" data-testid="checkout">Checkout</a>
  <div class="order-summary"><h2>Order</h2><button>Pay now</button></div>
  <div class="profile-card"><h2>Ada</h2><p>Tester of things</p></div>
  <ul class="tag-list"><li class="tag-chip">alpha</li><li class="tag-chip">beta</li></ul>
  <button class="btn-delete-draft">Remove draft</button>
  <button class="btn btn-archive-order">Archive</button> <button class="btn btn-outline">Discard</button>
  <button name="save-draft">Save</button>
  <p class="order-number">Order ${Date.now()}-3</p>
</main>`;

// The same page before those changes (ACCOUNT_PAGE=before), where the tests before healing pass: the green run whose
// record the locator check compares test-ID, CSS and XPath locators against. Its order number is another timestamp.
const BEFORE = `
<header><a href="#home">Home</a> <a href="#settings">Settings</a></header>
<main>
  <h1>Account</h1>
  <label>Name <input name="display"></label>
  <button data-testid="login-btn">Sign in</button>
  <button>Delete</button>
  <button>Checkout</button>
  <div class="order-box"><h2>Order</h2><button>Pay now</button></div>
  <div class="user-card"><h2>Ada</h2><p>Tester of things</p></div>
  <ul class="tag-list"><li class="tag">alpha</li><li class="tag">beta</li></ul>
  <button class="btn-remove">Remove draft</button>
  <button class="btn btn-archive">Archive</button> <button class="btn btn-outline">Discard</button>
  <button name="save">Save</button>
  <p class="order-no">Order ${Date.now() - 86400000}-3</p>
</main>`;

// The project's own fixture, as consumer projects have: every test starts on the account page.
export const test = base.extend<{ account: void }>({
  account: [async ({ page }, use) => {
    await page.setContent(process.env.ACCOUNT_PAGE === 'before' ? BEFORE : ACCOUNT);
    await use();
  }, { auto: true }],
});

export { expect };
