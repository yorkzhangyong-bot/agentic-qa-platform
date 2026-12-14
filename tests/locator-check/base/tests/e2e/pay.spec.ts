import { test } from '@playwright/test';
import { CartPage } from '../pages/CartPage';

test('pays the order', async ({ page }) => {
  await page.goto('/cart');
  await new CartPage(page).payButton().click();
});
