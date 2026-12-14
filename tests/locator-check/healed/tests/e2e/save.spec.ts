import { test } from '@playwright/test';

test('saves the draft', async ({ page }) => {
  await page.goto('/drafts');
  // XPath: the button's name attribute is all that tells it from the others
  await page.locator('//button[@name="save-draft"]').click();
});
