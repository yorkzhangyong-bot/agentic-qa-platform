import { test, expect } from '@playwright/test';

test('shows the order number', async ({ page }) => {
  await page.goto('/orders');
  // CSS: its only text is test data
  await expect(page.locator('.order-number')).toBeVisible();
});
