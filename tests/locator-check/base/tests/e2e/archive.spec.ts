import { test } from '@playwright/test';

test('archives the order', async ({ page }) => {
  await page.goto('/orders');
  await page.locator('.btn-archive').click();
});
