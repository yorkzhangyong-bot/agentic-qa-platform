import { test, expect } from '@playwright/test';

// Selector drift: the button now reads "Log in", and the test still looks for "Sign in".
test('logs in', async ({ page }) => {
  await page.setContent('<h1>Welcome</h1><button>Log in</button>');
  await page.getByRole('button', { name: 'Sign in' }).click({ timeout: 2000 });
  await expect(page.getByRole('heading')).toHaveText('Welcome');
});

test('shows the title', async ({ page }) => {
  await page.setContent('<h1>Welcome</h1>');
  await expect(page.getByRole('heading')).toHaveText('Welcome');
});
