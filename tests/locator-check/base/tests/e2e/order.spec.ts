import { test, expect } from '@playwright/test';

test('shows the order number', async ({ page }) => {
  await page.goto('/orders');
  await expect(page.locator('.order-no')).toBeVisible();
});
