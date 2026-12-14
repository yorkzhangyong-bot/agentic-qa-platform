import { test, expect } from '@playwright/test';

test('shows the profile card', async ({ page }) => {
  await page.goto('/profile');
  // CSS: a layout container, no role or accessible name
  const card = page.locator('.profile-card');
  await expect(card.getByRole('heading', { name: 'Ada' })).toBeVisible();
});
