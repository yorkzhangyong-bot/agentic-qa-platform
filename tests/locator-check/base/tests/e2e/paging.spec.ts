import { test } from '@playwright/test';

test('opens the second page', async ({ page }) => {
  await page.goto('/articles');
  await page.locator('.page-link.current').click();
});
