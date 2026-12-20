import { test, expect } from '@playwright/test';

test('adds item to cart', async ({ page }) => {
  await page.goto('/products/espresso-machine');
  await expect(page.getByRole('button', { name: 'Add to cart' })).toBeVisible();
  await page.getByRole('button', { name: 'Add to cart' }).click();
  await expect(page.getByTestId('cart-count')).toHaveText('1');
});

test('applies the welcome discount', async ({ page, request }) => {
  await request.post('/api/test/cart', { data: { items: [{ sku: 'TEE-02', qty: 1, price: 20 }] } });
  await page.goto('/cart');
  await page.getByLabel('Discount code').fill('WELCOME10');
  await page.getByRole('button', { name: 'Apply' }).click();
  await expect(page.getByTestId('cart-total')).toHaveText('$18.00');
});
