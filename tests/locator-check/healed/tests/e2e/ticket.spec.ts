import { test, expect } from '@playwright/test';

test('shows the ticket', async ({ page }) => {
  await page.goto('/support');
  // CSS: its only text is test data
  await expect(page.locator('.ticket-number')).toBeVisible();
});
