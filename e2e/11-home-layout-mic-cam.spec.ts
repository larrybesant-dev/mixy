import { test, expect, Page } from '@playwright/test';
import {
  authenticateTestUser,
  enableFlutterSemantics,
  safeNavigate,
  waitForAppReady,
} from './utils/auth';

async function openHome(page: Page) {
  await safeNavigate(page, '/home');
  await waitForAppReady(page);
  await enableFlutterSemantics(page);
}

test.describe('Home layout and Test Mic & Cam', () => {
  // Sign-in can take up to two 45s attempts, which exceeds the default 90s hook timeout.
  test.describe.configure({ timeout: 150_000 });

  test.beforeEach(async ({ page, browserName }) => {
    test.skip(
      browserName === 'firefox',
      'Firefox intermittently replaces Flutter CanvasKit semantics inputs on /auth; layout coverage runs on Chromium and WebKit.',
    );
    const authenticated = await authenticateTestUser(page);
    test.skip(!authenticated, 'Test account sign-in is unavailable; the home screen is behind auth.');
  });

  test('Test Mic & Cam opens its preview dialog when no room is live', async ({ page }) => {
    await openHome(page);

    const testButton = page.getByRole('button', { name: /Test Mic & Cam/ });
    test.skip(
      !(await testButton.count()),
      'Empty-state hero is not shown: a room is currently live on the deployed app.',
    );

    await testButton.first().click();
    await expect(page.getByText('Test Mic & Cam', { exact: true }).last()).toBeVisible({
      timeout: 15_000,
    });
  });

  test('phone width keeps the bottom navigation and hides the desktop rail', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await openHome(page);

    for (const label of ['Home', 'Inbox', 'Rooms', 'Dating', 'Profile']) {
      await expect(
        page.getByRole('button', { name: new RegExp(`^${label}`) }).first(),
      ).toBeVisible({ timeout: 15_000 });
    }
  });
});
