import { expect, test, type BrowserContext, type Page } from '@playwright/test';

import {
  emulatorEnabled,
  localAccounts,
  markRoomAsTest,
  navigateInApp,
  signIn,
} from './utils/emulator-session';

test.use({
  launchOptions: {
    args: ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'],
  },
});

// Records every RTCPeerConnection the app creates so the test can read real negotiated state.
async function recordPeerConnections(context: BrowserContext): Promise<void> {
  await context.addInitScript(() => {
    const NativePeerConnection = window.RTCPeerConnection;
    const recorded: RTCPeerConnection[] = [];
    (window as unknown as { __peerConnections: RTCPeerConnection[] }).__peerConnections = recorded;
    window.RTCPeerConnection = class extends NativePeerConnection {
      constructor(...args: ConstructorParameters<typeof RTCPeerConnection>) {
        super(...args);
        recorded.push(this);
      }
    } as typeof RTCPeerConnection;
  });
}

async function remoteMediaState(page: Page): Promise<{ connected: boolean; liveRemoteTracks: number }> {
  return page.evaluate(() => {
    const pcs = (window as unknown as { __peerConnections?: RTCPeerConnection[] }).__peerConnections ?? [];
    const connected = pcs.filter((pc) => pc.connectionState === 'connected');
    const liveRemoteTracks = connected.reduce(
      (count, pc) =>
        count +
        pc
          .getReceivers()
          .filter((receiver) => receiver.track.readyState === 'live' && !receiver.track.muted).length,
      0,
    );
    return { connected: connected.length > 0, liveRemoteTracks };
  });
}

test.describe('WebRTC peer flow', () => {
  test.skip(
    !emulatorEnabled,
    'Run through npm run test:e2e:emulator with Firebase emulators.',
  );

  test('Alpha and Beta negotiate a peer connection and receive each other media', async ({
    browser,
  }) => {
    const accounts = localAccounts();
    expect(accounts).toHaveLength(2);

    const alphaContext = await browser.newContext({ permissions: ['camera', 'microphone'] });
    const betaContext = await browser.newContext({ permissions: ['camera', 'microphone'] });
    await recordPeerConnections(alphaContext);
    await recordPeerConnections(betaContext);
    const alphaPage = await alphaContext.newPage();
    const betaPage = await betaContext.newPage();

    try {
      await signIn(alphaPage, accounts[0]);
      await navigateInApp(alphaPage, '/rooms/create');
      await alphaPage.getByRole('textbox').first().click();
      await alphaPage.keyboard.type('WebRTC Peer Flow Room');
      await alphaPage.getByRole('button', { name: /START ROOM NOW/ }).click();
      await expect(alphaPage).toHaveURL(/\/rooms\/room\/[^/?#]+/);
      const roomId = new URL(alphaPage.url()).pathname.split('/').pop();
      expect(roomId).toBeTruthy();
      await markRoomAsTest(roomId!);

      await signIn(betaPage, accounts[1]);
      await navigateInApp(betaPage, `/rooms/room/${roomId}`);

      // Entry starts on its own and can fall back to RETRY ENTRY; click it only when offered.
      for (const page of [alphaPage, betaPage]) {
        const retry = page.getByRole('button', { name: /RETRY ENTRY/ });
        if (await retry.isVisible()) {
          await retry.click();
        }
        // The camera control only renders once the room join has completed.
        await expect(page.getByRole('button', { name: /^Camera/ })).toBeVisible({ timeout: 60_000 });
      }

      // Alpha publishes video; Beta is the viewer that must receive it.
      await alphaPage.getByRole('button', { name: 'Camera Off' }).click();
      await expect(alphaPage.getByRole('button', { name: 'Camera', exact: true })).toBeVisible();

      for (const page of [alphaPage, betaPage]) {
        await expect
          .poll(async () => (await remoteMediaState(page)).connected, { timeout: 45_000 })
          .toBe(true);
        await expect
          .poll(async () => (await remoteMediaState(page)).liveRemoteTracks, { timeout: 30_000 })
          .toBeGreaterThan(0);
      }
    } finally {
      await alphaContext.close();
      await betaContext.close();
    }
  });
});
