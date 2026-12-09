import { expect, test, type Browser, type Page } from '@playwright/test';

import { emulatorEnabled, localAccounts, signIn, type LocalAccount } from './utils/emulator-session';

const authBase = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const firestoreBase = 'http://127.0.0.1:8085/v1/projects/mixvy-v2/databases/(default)/documents';

type SignedInUser = { uid: string; idToken: string };

async function signInViaEmulator(account: LocalAccount): Promise<SignedInUser> {
  const response = await fetch(`${authBase}/accounts:signInWithPassword?key=fake-api-key`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: account.email, password: account.password, returnSecureToken: true }),
  });
  expect(response.ok, `emulator sign-in failed for ${account.email}`).toBe(true);
  const body = (await response.json()) as { localId: string; idToken: string };
  return { uid: body.localId, idToken: body.idToken };
}

// Reads presence/{uid} as the given viewer, so Firestore rules are exercised for cross-user access.
async function readPresenceAs(viewer: SignedInUser, targetUid: string): Promise<{ isOnline: boolean } | null> {
  const response = await fetch(`${firestoreBase}/presence/${targetUid}`, {
    headers: { Authorization: `Bearer ${viewer.idToken}` },
  });
  if (response.status === 404) return null;
  expect(response.ok, `presence read failed with status ${response.status}`).toBe(true);
  const doc = (await response.json()) as { fields?: Record<string, { booleanValue?: boolean }> };
  return { isOnline: doc.fields?.isOnline?.booleanValue === true };
}

async function openSignedInPage(browser: Browser): Promise<{ page: Page; close: () => Promise<void> }> {
  const context = await browser.newContext();
  const page = await context.newPage();
  return { page, close: () => context.close() };
}

test.describe('two-user presence', () => {
  test.skip(!emulatorEnabled, 'requires the Firebase emulator suite (FIREBASE_EMULATOR_E2E=1)');

  test('Beta sees Alpha online after Alpha signs in', async ({ browser }) => {
    const [alphaAccount, betaAccount] = localAccounts();
    expect(alphaAccount && betaAccount, 'two local accounts are required').toBeTruthy();

    const alpha = await signInViaEmulator(alphaAccount);
    const beta = await signInViaEmulator(betaAccount);

    const alphaSession = await openSignedInPage(browser);
    const betaSession = await openSignedInPage(browser);
    try {
      await signIn(alphaSession.page, alphaAccount);
      await signIn(betaSession.page, betaAccount);

      await expect
        .poll(async () => (await readPresenceAs(beta, alpha.uid))?.isOnline ?? false, {
          timeout: 60_000,
          intervals: [1_000, 2_000, 3_000],
          message: 'Beta should read Alpha as online from presence/{alphaUid}',
        })
        .toBe(true);

      expect((await readPresenceAs(alpha, alpha.uid))?.isOnline).toBe(true);
    } finally {
      await alphaSession.close();
      await betaSession.close();
    }
  });
});
