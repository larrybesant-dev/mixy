import { Locator, Page, expect } from '@playwright/test';
import { activateWorkerCredentials } from './credentials';

const AUTH_STEP_TIMEOUT_MS = 45000;

class InvalidAppEndpointError extends Error {}

async function withTimeout<T>(promise: Promise<T>, timeoutMs: number, label: string): Promise<T> {
  return await Promise.race([
    promise,
    new Promise<T>((_, reject) => {
      setTimeout(() => reject(new Error(`${label} timed out after ${timeoutMs}ms`)), timeoutMs);
    }),
  ]);
}

/**
 * Flutter Web (CanvasKit) renders the UI to a <canvas> and does not expose real
 * interactive DOM elements until its semantics/accessibility tree is activated.
 * Until then, the only real element in the DOM is a <flt-semantics-placeholder>
 * used to detect assistive technology. Playwright's actionability checks refuse
 * to click it directly (it reports as "outside the viewport"), so we dispatch a
 * synthetic click at its bounding box instead. This must run before any
 * input/button locators are used against the app.
 */
export async function enableFlutterSemantics(page: Page): Promise<void> {
  try {
    const accessibilityButton = page.getByRole('button', {
      name: 'Enable accessibility',
    });
    if (await accessibilityButton.count()) {
      await accessibilityButton.evaluate((element) => {
        (element as HTMLElement).click();
      });
    } else {
      const semanticsPlaceholder = page.locator('flt-semantics-placeholder');
      if (await semanticsPlaceholder.count()) {
        await semanticsPlaceholder.evaluate((element) => {
          (element as HTMLElement).click();
        });
      } else {
        await page.keyboard.press('Tab');
      }
    }
    await page.waitForTimeout(500);
  } catch {
    // Semantics may already be enabled, or the placeholder may not be present yet - ignore.
  }
}

export async function waitForAppReady(page: Page): Promise<void> {
  await page.waitForLoadState('domcontentloaded');
  await expect(page.locator('body')).toBeVisible({ timeout: 30000 });
  await expect
    .poll(
      async () =>
        await page
          .locator('flt-semantics-placeholder, flt-semantics, flt-glass-pane, flutter-view, canvas, button, [role="button"], input')
          .count(),
      {
        timeout: 30000,
        message: 'Expected app readiness markers to be present'
      }
    )
    .toBeGreaterThan(0);
}

async function assertMixvyAppEndpoint(page: Page): Promise<boolean> {
  await enableFlutterSemantics(page);
  const currentUrl = new URL(page.url());
  const title = await page.title();
  const endpointText = await page.locator('body').innerText().catch(() => '');
  const isDartDevTools =
    currentUrl.port === '9100' ||
    title.toLowerCase().includes('devtools') ||
    endpointText.includes('No client connection') ||
    endpointText.includes('page cannot be found') ||
    endpointText.includes("What's new in DevTools?");

  if (isDartDevTools) {
    throw new InvalidAppEndpointError(
      `PLAYWRIGHT_BASE_URL points to Dart DevTools (${page.url()}), not the MixVy Flutter app.`,
    );
  }

  const authControls = page.locator(
    'input[aria-label*="mail" i]:visible, input[type="email"]:visible, input[aria-label*="password" i]:visible, input[type="password"]:visible',
  );
  const loginButton = page.getByRole('button', {
    name: /^(log in|sign in)$/i,
  }).first();
  let lastSemanticsAttempt = Date.now();
  let hasAuthControls = await expect
    .poll(async () => {
      const count = await authControls.count();
      if (count < 2 && Date.now() - lastSemanticsAttempt >= 5000) {
        lastSemanticsAttempt = Date.now();
        await enableFlutterSemantics(page);
      }
      return authControls.count();
    }, {
      timeout: 45000,
      message: 'Expected MixVy email and password controls after Flutter startup',
    })
    .toBeGreaterThanOrEqual(2)
    .then(() => true)
    .catch(() => false);
  if (!hasAuthControls && new URL(page.url()).pathname.includes('/auth')) {
    const hasLoginButton = await loginButton.isVisible().catch(() => false);
    if (hasLoginButton) {
      await loginButton.click();
      hasAuthControls = await expect
        .poll(() => authControls.count(), {
          timeout: 15000,
          message: 'Expected email and password controls after opening Log In',
        })
        .toBeGreaterThanOrEqual(2)
        .then(() => true)
        .catch(() => false);
    }
  }
  if (!hasAuthControls) {
    if (!new URL(page.url()).pathname.includes('/auth')) {
      return false;
    }
    throw new InvalidAppEndpointError(
      `The endpoint ${page.url()} does not expose the MixVy authentication screen.`,
    );
  }
  return true;
}

/**
 * Authenticates a user in the test environment by logging into the Flutter web app
 * Uses the real email/password form so the app owns a persistent Firebase session.
 */
export async function authenticateTestUser(page: Page): Promise<boolean> {
  activateWorkerCredentials();
  const testEmail = process.env.TEST_EMAIL || 'test@example.com';
  const testPassword = process.env.TEST_PASSWORD || 'Test123456!';
  const authRequired = `${process.env.AUTH_REQUIRED ?? ''}`.toLowerCase() === '1' || `${process.env.AUTH_REQUIRED ?? ''}`.toLowerCase() === 'true';

  try {

    // Navigate to auth page
    await page.goto('/auth', { waitUntil: 'domcontentloaded' });
    await page.waitForTimeout(2000);
    if (!(await assertMixvyAppEndpoint(page))) {
      return true;
    }

    // Method 1: Try standard email/password form
    for (let attempt = 1; attempt <= 2; attempt++) {
      const authSuccess = await withTimeout(
        tryEmailPasswordAuth(page, testEmail, testPassword),
        AUTH_STEP_TIMEOUT_MS,
        'email/password authentication'
      ).catch((error) => {
        console.warn(
          `Email/password authentication timed out: ${
            error instanceof Error ? error.message : String(error)
          }`,
        );
        return false;
      });
      if (authSuccess) {
        console.log('✓ Authenticated via email/password form');
        return true;
      }
      if (attempt === 1) {
        await page.goto('/auth', { waitUntil: 'domcontentloaded' });
        await page.waitForTimeout(1000);
        if (!(await assertMixvyAppEndpoint(page))) {
          return true;
        }
      }
    }

    if (authRequired) {
      console.warn('⚠ Could not authenticate with the app and guest fallback is disabled (AUTH_REQUIRED=1).');
      return false;
    }

    // Method 3: Try guest access fallback
    const guestSuccess = await withTimeout(
      tryGuestAccess(page),
      AUTH_STEP_TIMEOUT_MS,
      'guest access fallback'
    ).catch(() => false);
    if (guestSuccess) {
      console.log('✓ Accessed as guest');
      return true;
    }

    console.warn('⚠ Could not authenticate - tests may require authentication');
    return false;

  } catch (error) {
    if (error instanceof InvalidAppEndpointError) {
      throw error;
    }
    console.log(`⚠ Authentication error: ${error instanceof Error ? error.message : String(error)}`);
    return false;
  }
}

/**
 * Attempts email/password authentication via the UI
 */
async function tryEmailPasswordAuth(page: Page, email: string, password: string): Promise<boolean> {
  try {
    // Flutter Web doesn't expose real <input>/<button> DOM nodes until semantics
    // are activated - do this first or every locator below finds nothing.
    await enableFlutterSemantics(page);

    // Real DOM attributes (verified against the live app): type="text" with an
    // empty placeholder, identified via aria-label instead (e.g. "Email address").
    const emailInput = page.locator(
      'input[aria-label*="mail" i]:visible, input[type="email"]:visible, input[placeholder*="mail" i]:visible'
    ).first();

    if ((await emailInput.count()) === 0) {
      const openLoginButton = page.getByRole('button', {
        name: /^(log in|sign in)$/i,
      }).first();
      if (!(await openLoginButton.isVisible().catch(() => false))) {
        return false;
      }
      await openLoginButton.click();
      await expect(emailInput).toBeVisible({ timeout: 15000 });
    }

    await enterFlutterText(emailInput, email);
    await page.waitForTimeout(500);

    // Find and fill password field
    const passwordInput = page.locator(
      'input[aria-label="Password" i]:visible, input[type="password"]:visible, input[placeholder*="password" i]:visible',
    ).first();
    await enterFlutterText(passwordInput, password);
    await page.waitForTimeout(500);

    // Find and click login button
    const loginButton = page.locator(
      '[role="button"]:visible, button:visible',
    ).filter({ hasText: /^(sign in|log in|login)$/i }).first();
    await loginButton.evaluate((element) => {
      (element as HTMLElement).click();
    });

    // Verify auth success: the modern Firebase JS SDK (firebase_auth v6+) persists
    // sessions in IndexedDB, not the legacy `firebase:authUser:*` localStorage key,
    // so the real signal is GoRouter navigating away from the /auth route once the
    // app confirms the session.
    try {
      await page.waitForURL((url) => !url.pathname.includes('/auth'), { timeout: 20000 });
      return true;
    } catch (error) {
      const visibleText = await page.locator('body').innerText().catch(() => '');
      console.warn(
        `Email/password authentication did not leave /auth: ${
          error instanceof Error ? error.message : String(error)
        }\nVisible UI: ${visibleText.slice(-1000)}`,
      );
      return false;
    }
  } catch (error) {
    console.warn(
      `Email/password authentication failed before navigation: ${
        error instanceof Error ? error.message : String(error)
      }`,
    );
    return false;
  }
}

async function enterFlutterText(
  input: Locator,
  value: string,
): Promise<void> {
  await input.fill(value, { timeout: 5000 }).catch(() => {});
  const entered = await input.inputValue({ timeout: 5000 }).catch(() => '');
  if (entered === value) return;

  await input.evaluate((element, nextValue) => {
    const textInput = element as HTMLInputElement;
    textInput.focus();
    textInput.value = nextValue;
    textInput.dispatchEvent(
      new InputEvent('input', {
        bubbles: true,
        data: nextValue,
        inputType: 'insertText',
      }),
    );
    textInput.dispatchEvent(new Event('change', { bubbles: true }));
  }, value);
  if (await input.inputValue({ timeout: 5000 }).catch(() => '') !== value) {
    throw new Error('Flutter text field did not accept the requested value.');
  }
}

/**
 * Attempts to access as guest
 */
async function tryGuestAccess(page: Page): Promise<boolean> {
  try {
    // Look for guest/anonymous login button
    const guestButton = page.locator('button:has-text("Guest"), button:has-text("GUEST"), button:has-text("Enter as Guest"), text=ENTER AS GUEST').first();
    
    if (await guestButton.isVisible().catch(() => false)) {
      await guestButton.click();
      await waitForAppReady(page);
      return true;
    }

    return false;
  } catch (e) {
    return false;
  }
}

/**
 * Navigates to a page with retry logic
 */
export async function safeNavigate(page: Page, path: string, maxRetries: number = 2): Promise<void> {
  let lastError: Error | null = null;
  
  for (let i = 0; i < maxRetries; i++) {
    try {
      await page.goto(path, { waitUntil: 'commit', timeout: 20000 });
      await expect(page.locator('body')).toBeVisible({ timeout: 20000 });
      await expect
        .poll(
          () => page.locator('flt-semantics-placeholder, flt-glass-pane, flutter-view, canvas, [flt-semantics], button, [role="button"], input').count(),
          { timeout: 20000, message: `Expected app readiness after navigating to ${path}` },
        )
        .toBeGreaterThan(0);
      return;
    } catch (error) {
      lastError = error instanceof Error ? error : new Error(String(error));
      if (lastError.message.includes('NS_BINDING_ABORTED')) {
        const redirectedAppReady = await expect
          .poll(
            () => page.locator('flt-semantics-placeholder, flt-glass-pane, flutter-view, canvas, [flt-semantics], button, [role="button"], input').count(),
            { timeout: 20000, message: `Expected redirected app readiness after navigating to ${path}` },
          )
          .toBeGreaterThan(0)
          .then(() => true)
          .catch(() => false);
        if (redirectedAppReady) {
          return;
        }
      }
      if (i + 1 < maxRetries) {
        await page.waitForTimeout(2000 * (i + 1));
      }
    }
  }
  
  if (lastError) {
    throw lastError;
  }
}

/**
 * Checks if user is authenticated by looking for auth tokens in local storage
 */
export async function isUserAuthenticated(page: Page): Promise<boolean> {
  try {
    // The modern Firebase JS SDK (firebase_auth v6+) persists sessions in
    // IndexedDB, not the legacy `firebase:authUser:*` localStorage key. The
    // reliable signal available to Playwright is whether the app is currently
    // sitting on the /auth route (unauthenticated) or not.
    return !new URL(page.url()).pathname.includes('/auth');
  } catch (error) {
    console.log('Could not check authentication status');
    return false;
  }
}
