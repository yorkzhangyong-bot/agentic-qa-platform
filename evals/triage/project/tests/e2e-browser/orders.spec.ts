import { test, expect } from '@playwright/test';

test('lists orders newest first', async ({ page }) => {
  await page.goto('/orders');
  const firstRow = page.getByTestId('order-number').first();
  await expect(firstRow).toHaveText('Order #105');
});

test('shows the order number after checkout', async ({ page, request }) => {
  await request.post('/api/test/cart', { data: { items: [{ sku: 'MUG-01', qty: 2, price: 10 }] } });
  await page.goto('/checkout');
  await page.getByRole('button', { name: 'Place order' }).click();
  await expect(page.getByRole('heading', { name: /^Order #\d+$/ })).toBeVisible();
});
