import { type Locator, type Page } from '@playwright/test';

export class CartPage {
  readonly summary: Locator;

  constructor(page: Page) {
    this.summary = page.locator('.order-box');
  }

  payButton(): Locator {
    return this.summary.getByRole('button', { name: 'Pay now' });
  }
}
