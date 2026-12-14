import { test, expect } from '@playwright/test';

test('shows the export job', async ({ page }) => {
  await page.goto('/exports');
  // CSS: its only text is test data
  await expect(page.locator('.export-status')).toBeVisible();
});
