import { test } from '@playwright/test';

test('archives the order', async ({ page }) => {
  await page.goto('/orders');
  // CSS: the button's class is all that tells it from the others
  await page.locator('.btn-outline').click();
});
