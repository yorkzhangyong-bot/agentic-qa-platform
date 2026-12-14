import { test } from '@playwright/test';

test('opens the second page', async ({ page }) => {
  await page.goto('/articles');
  // CSS: the page links have no other name than their number
  await page.locator('.page-item.active a').click();
});
