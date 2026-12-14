import { test } from '@playwright/test';

test('removes the draft', async ({ page }) => {
  await page.goto('/drafts');
  // CSS: the button's class is all that tells it from the others
  await page.locator('.btn-delete-draft').click();
});
