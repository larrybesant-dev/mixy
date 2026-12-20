import { expect, type Page } from '@playwright/test';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import { authenticateTestUser, enableFlutterSemantics, waitForAppReady } from './auth';

export type LocalAccount = {
  email: string;
  password: string;
};

export const emulatorEnabled = process.env.FIREBASE_EMULATOR_E2E === '1';

export async function markRoomAsTest(roomId: string): Promise<void> {
  const adminApp =
    getApps().find((candidate) => candidate.name === 'local-e2e') ??
    initializeApp({ projectId: 'mixvy-v2' }, 'local-e2e');
  const roomRef = getFirestore(adminApp).collection('rooms').doc(roomId);
  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline) {
    if ((await roomRef.get()).exists) {
      await roomRef.update({ isTestRoom: true });
      return;
    }
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  throw new Error(`Room ${roomId} was not created within 30 seconds.`);
}

function restoreEnv(key: string, value: string | undefined): void {
  if (value === undefined) {
    delete process.env[key];
  } else {
    process.env[key] = value;
  }
}

export function localAccounts(): LocalAccount[] {
  const parsed = JSON.parse(process.env.TEST_ACCOUNTS_JSON ?? '{}') as {
    accounts?: LocalAccount[];
  };
  return parsed.accounts ?? [];
}

export async function signIn(page: Page, account: LocalAccount): Promise<void> {
  // Restore the env afterwards: Playwright reuses workers, and later spec imports read TEST_ACCOUNTS_JSON.
  const previousAccounts = process.env.TEST_ACCOUNTS_JSON;
  const previousIndex = process.env.E2E_ACCOUNT_INDEX;
  process.env.TEST_ACCOUNTS_JSON = JSON.stringify({ accounts: [account] });
  process.env.E2E_ACCOUNT_INDEX = '0';
  try {
    expect(await authenticateTestUser(page)).toBe(true);
  } finally {
    restoreEnv('TEST_ACCOUNTS_JSON', previousAccounts);
    restoreEnv('E2E_ACCOUNT_INDEX', previousIndex);
  }
  await waitForAppReady(page);
  await enableFlutterSemantics(page);
  await expect(page).not.toHaveURL(/\/auth(?:$|[/?#])/);
}

// page.goto would reload the app and drop the emulator auth session, so route in-app.
export async function navigateInApp(page: Page, route: string): Promise<void> {
  await page.evaluate((target) => {
    window.history.pushState({}, '', target);
    window.dispatchEvent(new PopStateEvent('popstate', { state: {} }));
  }, route);
  await expect(page).toHaveURL(new RegExp(`${route}(?:$|[/?#])`));
}
