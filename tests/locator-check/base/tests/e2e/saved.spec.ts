import { test, expect } from '@playwright/test';

test('shows when the draft was saved', async ({ page }) => {
  await page.goto('/drafts');
  await expect(page.locator('.saved-at')).toBeVisible();
});
