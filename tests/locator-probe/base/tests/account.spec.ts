import { test, expect } from './fixtures';
import { AccountPage } from './pages/AccountPage';

test('opens the settings', async ({ page }) => {
  await page.getByText('Settings').click();
});

test('signs in', async ({ page }) => {
  await page.getByTestId('login-btn').click();
});

test('edits the display name', async ({ page }) => {
  await page.getByLabel('Name', { exact: true }).fill('Ada');
});

test('cancels through the page object', async ({ page }) => {
  await new AccountPage(page).cancel.click();
});

test('shows the checkout', async ({ page }) => {
  await expect(page.getByRole('button', { name: 'Checkout' })).toBeVisible();
});

test('pays through the order summary', async ({ page }) => {
  await new AccountPage(page).payButton().click();
});

test('shows the profile card', async ({ page }) => {
  const card = page.locator('.user-card');
  await expect(card.getByRole('heading', { name: 'Ada' })).toBeVisible();
});

test('lists the tags', async ({ page }) => {
  const tags = page.locator('.tag-list');
  await expect(tags.locator('.tag')).toHaveCount(2);
  await expect(page.locator('nav .tag')).toHaveCount(0);
});

test('removes the draft', async ({ page }) => {
  await page.locator('.btn-remove').click();
});

test('archives the order', async ({ page }) => {
  await page.locator('.btn-archive').click();
});

test('saves the draft', async ({ page }) => {
  await page.locator('xpath=//button[@name="save"]').click();
});

test('shows the order number', async ({ page }) => {
  await expect(page.locator('.order-no')).toBeVisible();
});
