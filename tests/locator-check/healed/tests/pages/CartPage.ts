import { type Locator, type Page } from '@playwright/test';

export class CartPage {
  readonly summary: Locator;

  constructor(page: Page) {
    // CSS: a layout container, no role or accessible name
    this.summary = page.locator('.order-summary');
  }

  payButton(): Locator {
    return this.summary.getByRole('button', { name: 'Pay now' });
  }
}
