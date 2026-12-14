import { test, expect } from '@playwright/test';

test('shows the ticket', async ({ page }) => {
  await page.goto('/support');
  await expect(page.locator('.ticket-no')).toBeVisible();
});
