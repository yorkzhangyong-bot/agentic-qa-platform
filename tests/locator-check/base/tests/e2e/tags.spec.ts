import { test, expect } from '@playwright/test';

test('lists the tags', async ({ page }) => {
  await page.goto('/');
  const tags = page.locator('.tag-list');
  await expect(tags.locator('.tag')).toHaveCount(2);
  await expect(page.locator('nav .tag')).toHaveCount(0);
});
