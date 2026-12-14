import { test, expect } from '@playwright/test';

test('shows the profile card', async ({ page }) => {
  await page.goto('/profile');
  const card = page.locator('.user-card');
  await expect(card.getByRole('heading', { name: 'Ada' })).toBeVisible();
});
