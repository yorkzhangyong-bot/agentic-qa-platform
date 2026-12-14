import { test, expect } from '@playwright/test';

test('lists the tags', async ({ page }) => {
  await page.goto('/');
  const tags = page.locator('.tag-list');
  // CSS: the chips have no role or name of their own; the test counts them
  await expect(tags.locator('.tag-chip')).toHaveCount(2);
  await expect(page.locator('nav .tag-chip')).toHaveCount(0);
});
