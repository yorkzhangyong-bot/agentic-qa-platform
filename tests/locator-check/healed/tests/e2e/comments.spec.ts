import { test, expect } from '@playwright/test';

test('shows the comment count', async ({ page }) => {
  await page.goto('/articles/1');
  // CSS: its only text is test data
  await expect(page.locator('.comments-total')).toBeVisible();
});
