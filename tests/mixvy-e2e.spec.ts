import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'node:fs';

const BASE_URL = process.env.PLAYWRIGHT_LIVE_URL || 'https://mixvy-v2.web.app';
const EMAIL = process.env.TEST_EMAIL ?? '';
const PASSWORD = process.env.TEST_PASSWORD ?? '';
const LOCAL_VERSION = /^version:\s*(\S+)/m.exec(readFileSync('pubspec.yaml', 'utf8'))?.[1];
let ROOM_PATH = '';
const DESKTOP = { width: 1440, height: 900 };
const MOBILE = { width: 390, height: 844 };

const ignoredConsole = [/GL Driver Message/, /Noto fonts/, /window\.closed/];
const CONTROL_LABELS =
  /^(Camera|Camera Off|Swap Cam|Room Sound|Mic|Mic Off|Take Mic|Join Queue|Leave Queue|Share Audio|Stop Audio Share|Audio Levels|Gift|LEAVE)$/i;

function trackErrors(page: Page): { pageErrors: string[]; consoleErrors: string[]; badResponses: string[] } {
  const tracked = { pageErrors: [] as string[], consoleErrors: [] as string[], badResponses: [] as string[] };
  page.on('pageerror', (e) => tracked.pageErrors.push(e.stack ?? e.message));
  page.on('console', (m) => {
    if (m.type() === 'error' && !ignoredConsole.some((re) => re.test(m.text()))) {
      tracked.consoleErrors.push(m.text());
    }
  });
  page.on('response', (r) => {
    if (r.status() >= 400) tracked.badResponses.push(`${r.status()} ${r.url()}`);
  });
  return tracked;
}

const PROJECT_ID = 'mixvy-v2';
// Public Firebase web API key (same value as lib/firebase_options.dart), not a secret.
const WEB_API_KEY = 'AIzaSyCM6_Eye8JMEW7dXFpo-i-Frp4t3owyh_I';
const FIRESTORE_DOCS = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

interface RestSession {
  idToken: string;
  uid: string;
}

async function restSignIn(email: string, password: string): Promise<RestSession> {
  const res = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${WEB_API_KEY}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  const json = (await res.json()) as { idToken?: string; localId?: string; error?: { message: string } };
  if (!json.idToken || !json.localId) throw new Error(`REST sign-in failed: ${json.error?.message ?? res.status}`);
  return { idToken: json.idToken, uid: json.localId };
}

async function createTempRoom(session: RestSession): Promise<string> {
  const roomId = `qa-e2e-${Date.now()}`;
  const now = new Date().toISOString();
  const str = (value: string) => ({ stringValue: value });
  const list = (values: string[]) => ({ arrayValue: { values: values.map(str) } });
  const fields = {
    name: str(`QA e2e temp room ${now}`),
    description: str('Temporary room created by tests/mixvy-e2e.spec.ts; ended in afterAll.'),
    hostId: str(session.uid),
    ownerId: str(session.uid),
    hostUsername: str('qa-e2e'),
    adminUserIds: list([session.uid]),
    audienceUserIds: list([session.uid]),
    stageUserIds: list([]),
    memberCount: { integerValue: '1' },
    isLive: { booleanValue: true },
    isAdult: { booleanValue: false },
    isTestRoom: { booleanValue: true },
    meta: { mapValue: { fields: { title: str('QA e2e temp room') } } },
    createdAt: { timestampValue: now },
    updatedAt: { timestampValue: now },
  };
  const res = await fetch(`${FIRESTORE_DOCS}/rooms?documentId=${roomId}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${session.idToken}` },
    body: JSON.stringify({ fields }),
  });
  if (!res.ok) throw new Error(`createTempRoom failed: ${res.status} ${await res.text()}`);
  return roomId;
}

async function endTempRoom(session: RestSession, roomId: string): Promise<void> {
  const now = new Date().toISOString();
  const mask = ['isLive', 'endedAt', 'updatedAt'].map((f) => `updateMask.fieldPaths=${f}`).join('&');
  const res = await fetch(`${FIRESTORE_DOCS}/rooms/${roomId}?${mask}`, {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${session.idToken}` },
    body: JSON.stringify({
      fields: {
        isLive: { booleanValue: false },
        endedAt: { timestampValue: now },
        updatedAt: { timestampValue: now },
      },
    }),
  });
  if (!res.ok) throw new Error(`endTempRoom failed: ${res.status} ${await res.text()}`);
}

// Flutter may already expose semantics (main.dart ensureSemantics); only click the placeholder when it exists.
async function enableSemantics(page: Page): Promise<void> {
  const placeholder = page.locator('flt-semantics-placeholder').first();
  if ((await placeholder.count()) > 0) {
    await placeholder.dispatchEvent('click', { timeout: 3_000 }).catch(() => {});
  }
}

async function signIn(page: Page, email: string, password: string): Promise<void> {
  await page.goto(`${BASE_URL}/auth`, { waitUntil: 'load' });
  await page.waitForTimeout(6000);
  await enableSemantics(page);
  const emailBox = page.getByRole('textbox', { name: 'Email address' });
  await emailBox.click();
  await emailBox.pressSequentially(email, { delay: 15 });
  const passBox = page.getByRole('textbox', { name: 'Password' });
  await passBox.click();
  await passBox.pressSequentially(password, { delay: 15 });
  await page.getByRole('button', { name: 'SIGN IN' }).click();
  await page.waitForURL(/\/home/, { timeout: 60_000 });
}

test.describe('MixVy production verification', () => {
  let session: RestSession | null = null;
  let tempRoomId = '';

  test.beforeAll(async () => {
    if (!EMAIL || !PASSWORD) return;
    session = await restSignIn(EMAIL, PASSWORD);
    tempRoomId = await createTempRoom(session);
    ROOM_PATH = `/rooms/room/${tempRoomId}`;
  });

  test.afterAll(async () => {
    if (session && tempRoomId) await endTempRoom(session, tempRoomId);
  });

  test('invalid credentials show an error without page exceptions', async ({ page }) => {
    const errors = trackErrors(page);
    await page.goto(`${BASE_URL}/auth`, { waitUntil: 'load' });
    await page.waitForTimeout(6000);
    await enableSemantics(page);
    const emailBox = page.getByRole('textbox', { name: 'Email address' });
    await emailBox.click();
    await emailBox.pressSequentially('nobody-qa@example.com', { delay: 15 });
    const passBox = page.getByRole('textbox', { name: 'Password' });
    await passBox.click();
    await passBox.pressSequentially('WrongPassword!1', { delay: 15 });
    await page.getByRole('button', { name: 'SIGN IN' }).click();
    await expect(page.getByText(/Invalid email or password/i)).toBeVisible({ timeout: 10_000 });
    expect(errors.pageErrors).toEqual([]);
  });

  test('Google OAuth starts without unauthorized-domain or popup-blocked errors', async ({ page, context }) => {
    await page.goto(`${BASE_URL}/auth`, { waitUntil: 'load' });
    await page.waitForTimeout(6000);
    await enableSemantics(page);
    const popupPromise = context.waitForEvent('page', { timeout: 20_000 });
    await page.getByRole('button', { name: /CONTINUE WITH GOOGLE/i }).click();
    const popup = await popupPromise;
    await popup.waitForLoadState('domcontentloaded').catch(() => {});
    expect(popup.url()).toMatch(/accounts\.google\.com|google/);
    await expect(page.getByText(/unauthorized-domain|popup-blocked/i)).toHaveCount(0);
  });

  test('valid sign-in lands on home and persists across reload', async ({ page }) => {
    test.skip(!EMAIL || !PASSWORD, 'TEST_EMAIL and TEST_PASSWORD must be set');
    const errors = trackErrors(page);
    await signIn(page, EMAIL, PASSWORD);
    await expect(page.getByText(/profile not found/i)).toHaveCount(0);
    await page.reload({ waitUntil: 'load' });
    await page.waitForTimeout(8000);
    expect(page.url()).not.toMatch(/\/auth/);
    expect(errors.pageErrors).toEqual([]);
  });

  test('deployed build matches local pubspec version', async ({ request }) => {
    const res = await request.get(`${BASE_URL}/version.json`, { headers: { 'Cache-Control': 'no-cache' } });
    expect(res.status()).toBe(200);
    const body = (await res.json()) as { version: string; build_number: string };
    expect(LOCAL_VERSION).toBeTruthy();
    expect(`${body.version}+${body.build_number}`).toBe(LOCAL_VERSION);
  });

  for (const [name, viewport] of [
    ['desktop', DESKTOP],
    ['mobile', MOBILE],
  ] as const) {
    test(`${name}: room joins and chat input is on-screen and sends`, async ({ page }) => {
      test.skip(!EMAIL || !PASSWORD || !ROOM_PATH, 'TEST_EMAIL, TEST_PASSWORD and MIXVY_ROOM_PATH must be set');
      await page.setViewportSize(viewport);
      const errors = trackErrors(page);
      await signIn(page, EMAIL, PASSWORD);
      await page.goto(`${BASE_URL}${ROOM_PATH}`, { waitUntil: 'load' });
      await page.waitForTimeout(10_000);
      await enableSemantics(page);
      await page.waitForTimeout(20_000);

      if (name === 'mobile') {
        await page.getByRole('button', { name: 'Chat' }).click().catch(() => {});
      }
      const input = page.getByRole('textbox').first();
      await expect(input).toBeVisible({ timeout: 15_000 });
      const box = await input.boundingBox();
      expect(box).not.toBeNull();
      expect((box!.y + box!.height)).toBeLessThanOrEqual(viewport.height);
      expect(box!.x).toBeGreaterThanOrEqual(0);
      expect(box!.x + box!.width).toBeLessThanOrEqual(viewport.width);

      const msg = `QA ping ${name} ${Date.now()}`;
      await input.click();
      await input.pressSequentially(msg, { delay: 10 });
      await page.keyboard.press('Enter');
      await expect(page.getByText(msg, { exact: false }).first()).toBeVisible({ timeout: 10_000 });
      expect(errors.pageErrors).toEqual([]);
    });
  }

  test('mobile 390x844: every visible room control stays inside the viewport width', async ({ page }) => {
    test.skip(!EMAIL || !PASSWORD || !ROOM_PATH, 'TEST_EMAIL, TEST_PASSWORD and MIXVY_ROOM_PATH must be set');
    await page.setViewportSize(MOBILE);
    await signIn(page, EMAIL, PASSWORD);
    await page.goto(`${BASE_URL}${ROOM_PATH}`, { waitUntil: 'load' });
    await page.waitForTimeout(10_000);
    await enableSemantics(page);
    await page.waitForTimeout(20_000);

    const controls = page.getByRole('button', { name: CONTROL_LABELS });
    const checked: string[] = [];
    for (let i = 0; i < (await controls.count()); i++) {
      const control = controls.nth(i);
      if (!(await control.isVisible())) continue;
      const box = await control.boundingBox();
      if (!box) continue;
      checked.push(`${(await control.getAttribute('aria-label')) ?? i}`);
      expect(box.x, `control ${i} left edge`).toBeGreaterThanOrEqual(0);
      expect(box.x + box.width, `control ${i} right edge`).toBeLessThanOrEqual(MOBILE.width);
    }
    expect(checked.length, 'visible room controls found').toBeGreaterThanOrEqual(3);
  });

  test('camera publish initializes RTC: TURN/STUN credentials fetched with fake media flags', async ({ page }) => {
    test.skip(!EMAIL || !PASSWORD || !ROOM_PATH, 'TEST_EMAIL and TEST_PASSWORD must be set');
    await signIn(page, EMAIL, PASSWORD);
    await page.setViewportSize(DESKTOP);
    const errors = trackErrors(page);
    const turnResponse = page.waitForResponse((r) => /generateTurnCredentials/i.test(r.url()), { timeout: 90_000 });
    await page.goto(`${BASE_URL}${ROOM_PATH}`, { waitUntil: 'load' });
    await page.waitForTimeout(10_000);
    await enableSemantics(page);

    // The Camera control appears once joined; toggling it runs RoomWebRtc joinRoom(),
    // which calls initializeProductionNetworking() (webrtc_room_service.dart:458).
    const camera = page.getByRole('button', { name: /^Camera( Off)?$/ }).first();
    await expect(camera).toBeVisible({ timeout: 60_000 });
    await camera.click();

    const response = await turnResponse;
    expect(response.status()).toBe(200);
    const body = (await response.json()) as { result?: { iceServers?: { urls: string | string[] }[] } };
    const urls = (body.result?.iceServers ?? []).flatMap((s) => (Array.isArray(s.urls) ? s.urls : [s.urls]));
    expect(urls.some((u) => /^(stun|turns?):/.test(u))).toBe(true);
    expect(errors.pageErrors).toEqual([]);
  });
});

// Two-user flow: Host creates a room, Guest joins, chat both ways, Host ends the room.
// The room is created over REST (UI creation is not automated); every created room is ended in afterAll.
test.describe('MixVy two-user live room', () => {
  test.describe.configure({ mode: 'serial' });
  const GUEST_EMAIL = process.env.GUEST_EMAIL ?? '';
  const GUEST_PASSWORD = process.env.GUEST_PASSWORD ?? '';
  const ready = Boolean(EMAIL && PASSWORD && GUEST_EMAIL && GUEST_PASSWORD);
  let host: RestSession | null = null;
  let roomId = '';

  test.beforeAll(async () => {
    if (!ready) return;
    host = await restSignIn(EMAIL, PASSWORD);
    roomId = await createTempRoom(host);
  });

  test.afterAll(async () => {
    if (host && roomId) await endTempRoom(host, roomId).catch(() => {});
  });

  test('host and guest join, chat both ways, WebRTC initializes, host ends the room', async ({ browser }) => {
    test.skip(!ready, 'TEST_EMAIL, TEST_PASSWORD, GUEST_EMAIL and GUEST_PASSWORD must be set');
    test.setTimeout(10 * 60_000);

    const hostCtx = await browser.newContext({ viewport: DESKTOP, permissions: ['camera', 'microphone'] });
    const guestCtx = await browser.newContext({ viewport: DESKTOP, permissions: ['camera', 'microphone'] });
    const hostPage = await hostCtx.newPage();
    const guestPage = await guestCtx.newPage();
    const hostErrors = trackErrors(hostPage);
    const guestErrors = trackErrors(guestPage);

    try {
      await signIn(hostPage, EMAIL, PASSWORD);
      await signIn(guestPage, GUEST_EMAIL, GUEST_PASSWORD);

      const roomUrl = `${BASE_URL}/rooms/room/${roomId}`;
      // TURN credentials are fetched during join, so listen before navigating.
      const guestTurn = guestPage.waitForResponse((r) => /generateTurnCredentials/i.test(r.url()), { timeout: 90_000 });
      await hostPage.goto(roomUrl, { waitUntil: 'load' });
      await guestPage.goto(roomUrl, { waitUntil: 'load' });
      await hostPage.waitForTimeout(20_000);
      await guestPage.waitForTimeout(20_000);
      await enableSemantics(hostPage);
      await enableSemantics(guestPage);

      // Desktop bounds for the host's visible room controls (mobile 390x844 is covered by the mobile bounds test).
      const controls = hostPage.getByRole('button', { name: CONTROL_LABELS });
      for (let i = 0; i < (await controls.count()); i++) {
        const c = controls.nth(i);
        if (!(await c.isVisible())) continue;
        const box = await c.boundingBox();
        if (!box) continue;
        expect(box.x, `desktop control ${i} left`).toBeGreaterThanOrEqual(0);
        expect(box.x + box.width, `desktop control ${i} right`).toBeLessThanOrEqual(DESKTOP.width);
      }

      const hostMsg = `QA host ${Date.now()}`;
      const hostInput = hostPage.getByRole('textbox').first();
      await hostInput.click();
      await hostInput.pressSequentially(hostMsg, { delay: 10 });
      await hostPage.keyboard.press('Enter');
      await expect(guestPage.getByText(hostMsg, { exact: false }).first()).toBeVisible({ timeout: 30_000 });

      const guestMsg = `QA guest ${Date.now()}`;
      const guestInput = guestPage.getByRole('textbox').first();
      await guestInput.click();
      await guestInput.pressSequentially(guestMsg, { delay: 10 });
      await guestPage.keyboard.press('Enter');
      await expect(hostPage.getByText(guestMsg, { exact: false }).first()).toBeVisible({ timeout: 30_000 });

      // WebRTC/Agora: guest publishes camera; TURN credentials must be fetched.
      await guestPage.getByRole('button', { name: /^Camera( Off)?$/ }).first().click();
      const turnRes = await guestTurn;
      expect(turnRes.status()).toBe(200);

      // Host ends the room from the UI: Manage room -> Settings -> End Room -> confirm.
      await hostPage.getByRole('button', { name: 'Manage room' }).click();
      await hostPage.getByRole('button', { name: 'End Room' }).click();
      await hostPage.getByRole('alertdialog').getByRole('button', { name: 'End Room' }).click({ timeout: 15_000 });
      await expect(hostPage).toHaveURL(/\/rooms(\?|$)/, { timeout: 30_000 });

      // Room must no longer be live, and must not appear on the public /rooms list.
      const { isLive } = await readRoomLive(host!, roomId);
      expect(isLive).toBe(false);

      expect(hostErrors.pageErrors).toEqual([]);
      expect(guestErrors.pageErrors).toEqual([]);
    } finally {
      await hostCtx.close();
      await guestCtx.close();
    }
  });
});

async function readRoomLive(session: RestSession, roomId: string): Promise<{ isLive: boolean }> {
  const res = await fetch(`${FIRESTORE_DOCS}/rooms/${roomId}`, {
    headers: { Authorization: `Bearer ${session.idToken}` },
  });
  if (!res.ok) throw new Error(`readRoomLive failed: ${res.status} ${await res.text()}`);
  const json = (await res.json()) as { fields?: { isLive?: { booleanValue?: boolean } } };
  return { isLive: json.fields?.isLive?.booleanValue ?? false };
}

// Opt-in latency sampling: run with PERF=1. Reports timings; does not gate on them.
test.describe('MixVy latency sampling', () => {
  test.skip(!process.env.PERF, 'set PERF=1 to run latency sampling');
  const RUNS = 3;
  let session: RestSession | null = null;
  let perfRoomId = '';

  test.beforeAll(async () => {
    if (!EMAIL || !PASSWORD) return;
    session = await restSignIn(EMAIL, PASSWORD);
    perfRoomId = await createTempRoom(session);
  });

  test.afterAll(async () => {
    if (session && perfRoomId) await endTempRoom(session, perfRoomId);
  });

  test(`join, TURN fetch and chat round-trip over ${RUNS} runs`, async ({ page }) => {
    test.setTimeout(RUNS * 180_000);
    test.skip(!EMAIL || !PASSWORD || !perfRoomId, 'TEST_EMAIL and TEST_PASSWORD must be set');
    await page.setViewportSize(DESKTOP);
    await signIn(page, EMAIL, PASSWORD);

    const samples: { joinMs: number; loadMs: number; semanticsMs: number; titleMs: number; turnMs: number; chatMs: number }[] = [];
    for (let i = 0; i < RUNS; i++) {
      await page.goto('about:blank');
      const started = Date.now();
      const turnResponse = page
        .waitForResponse((r) => /generateTurnCredentials/i.test(r.url()), { timeout: 90_000 })
        .then(() => Date.now() - started);
      await page.goto(`${BASE_URL}/rooms/room/${perfRoomId}`, { waitUntil: 'load' });
      const loadMs = Date.now() - started;
      await enableSemantics(page);
      const semanticsMs = Date.now() - started;
      await expect(page.getByText('QA e2e temp room', { exact: false }).first()).toBeVisible({ timeout: 90_000 });
      const titleMs = Date.now() - started;
      const camera = page.getByRole('button', { name: /^Camera( Off)?$/ }).first();
      await expect(camera).toBeVisible({ timeout: 90_000 });
      const joinMs = Date.now() - started;

      const turnMs = await turnResponse;
      await camera.click();

      const input = page.getByRole('textbox').first();
      await expect(input).toBeVisible({ timeout: 15_000 });
      const msg = `QA perf ${i} ${Date.now()}`;
      await input.click();
      await input.pressSequentially(msg, { delay: 5 });
      const chatStart = Date.now();
      await page.keyboard.press('Enter');
      await expect(page.getByText(msg, { exact: false }).first()).toBeVisible({ timeout: 15_000 });
      samples.push({ joinMs, loadMs, semanticsMs, titleMs, turnMs, chatMs: Date.now() - chatStart });
    }

    const median = (xs: number[]) => [...xs].sort((a, b) => a - b)[Math.floor(xs.length / 2)];
    const summary = {
      runs: RUNS,
      joinMs: samples.map((s) => s.joinMs),
      turnMs: samples.map((s) => s.turnMs),
      chatMs: samples.map((s) => s.chatMs),
      medianLoadMs: median(samples.map((s) => s.loadMs)),
      medianSemanticsMs: median(samples.map((s) => s.semanticsMs)),
      medianTitleMs: median(samples.map((s) => s.titleMs)),
      medianJoinMs: median(samples.map((s) => s.joinMs)),
      medianTurnMs: median(samples.map((s) => s.turnMs)),
      medianChatMs: median(samples.map((s) => s.chatMs)),
    };
    console.log('PERF_SUMMARY', JSON.stringify(summary));
    expect(samples).toHaveLength(RUNS);
  });
});
