import { test, expect } from '@playwright/test';

test('shows the author', async ({ page }) => {
  await page.goto('/articles/1');
  await expect(page.locator('.author-name')).toBeVisible();
});
