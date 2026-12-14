import { type Locator, type Page } from '@playwright/test';

export class AccountPage {
  readonly cancel: Locator;
  readonly summary: Locator;

  constructor(page: Page) {
    this.cancel = page.getByRole('button', { name: 'Delete' });
    this.summary = page.locator('.order-box');
  }

  payButton(): Locator {
    return this.summary.getByRole('button', { name: 'Pay now' });
  }
}
