import { test } from '@playwright/test';

test('removes the draft', async ({ page }) => {
  await page.goto('/drafts');
  await page.locator('.btn-remove').click();
});
