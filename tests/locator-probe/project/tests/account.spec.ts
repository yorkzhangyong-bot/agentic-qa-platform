import { test, expect } from './fixtures';
import { AccountPage } from './pages/AccountPage';

test('opens the settings', async ({ page }) => {
  await page.getByRole('banner').getByRole('link', { name: 'Settings' }).click();
});

test('signs in', async ({ page }) => {
  await page.getByTestId('sign-in-button').click();
});

test('edits the display name', async ({ page }) => {
  await page.getByLabel('Display name').fill('Ada');
});

test('cancels through the page object', async ({ page }) => {
  await new AccountPage(page).cancel.click();
});

test('shows the checkout', async ({ page }) => {
  await expect(page.getByTestId('checkout')).toBeVisible();
});

test('pays through the order summary', async ({ page }) => {
  await new AccountPage(page).payButton().click();
});

test('shows the profile card', async ({ page }) => {
  // CSS: a layout container, no role or accessible name
  const card = page.locator('.profile-card');
  await expect(card.getByRole('heading', { name: 'Ada' })).toBeVisible();
});

test('lists the tags', async ({ page }) => {
  const tags = page.locator('.tag-list');
  // CSS: the chips have no role or name of their own; the test counts them
  await expect(tags.locator('.tag-chip')).toHaveCount(2);
  await expect(page.locator('nav .tag-chip')).toHaveCount(0);
});
