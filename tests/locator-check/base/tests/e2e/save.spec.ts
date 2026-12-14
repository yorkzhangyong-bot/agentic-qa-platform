import { test } from '@playwright/test';

test('saves the draft', async ({ page }) => {
  await page.goto('/drafts');
  await page.locator('xpath=//button[@name="save"]').click();
});
