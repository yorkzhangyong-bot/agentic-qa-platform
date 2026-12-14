import { test, expect } from '@playwright/test';

test('shows the export job', async ({ page }) => {
  await page.goto('/exports');
  await expect(page.locator('.job-status')).toBeVisible();
});
