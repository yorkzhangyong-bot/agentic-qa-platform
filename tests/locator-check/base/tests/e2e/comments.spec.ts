import { test, expect } from '@playwright/test';

test('shows the comment count', async ({ page }) => {
  await page.goto('/articles/1');
  await expect(page.locator('.comment-count')).toBeVisible();
});
