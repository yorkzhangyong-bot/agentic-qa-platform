import { test, expect } from '@playwright/test';

test('shows when the draft was saved', async ({ page }) => {
  await page.goto('/drafts');
  // CSS: its only text is test data
  await expect(page.locator('.last-saved')).toBeVisible();
});
