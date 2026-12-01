const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const {get, ref, set} = require("firebase/database");

const PROJECT_ID = "mixvy-database-rules-test";
const ROOM_ID = "room-a";
const OWNER_ID = "camera-owner";
const VIEWER_ID = "camera-viewer";
const SESSION_ID = "session-a";

let testEnv;

test.before(async () => {
  const rules = fs.readFileSync(
      path.resolve(__dirname, "../../database.rules.json"),
      "utf8",
  );
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    database: {rules},
  });
});

test.after(async () => {
  await testEnv.cleanup();
});

test.beforeEach(async () => {
  await testEnv.clearDatabase();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await set(
        ref(
            context.database(),
            `status/${VIEWER_ID}/sessions/${SESSION_ID}`,
        ),
        {
          online: true,
          in_room: ROOM_ID,
          last_seen: Date.now(),
          cam_on: true,
          mic_on: false,
        },
    );
  });
});

/**
 * Builds a viewer-session reference for an authenticated test context.
 * @param {Object} context authenticated rules test context
 * @param {Object} ids optional owner and viewer IDs
 * @return {Object} Firebase Database reference
 */
function sessionRef(context, {
  ownerId = OWNER_ID,
  viewerId = VIEWER_ID,
} = {}) {
  return ref(
      context.database(),
      `camera_viewers/${ROOM_ID}/${ownerId}/${viewerId}/${SESSION_ID}`,
  );
}

/**
 * Returns a valid viewer-presence payload.
 * @return {Object}
 */
function validSession() {
  return {
    viewer_id: VIEWER_ID,
    stream_owner_id: OWNER_ID,
    stream_id: "remote_42",
    started_at: Date.now(),
  };
}

test("viewer writes their own session and camera owner reads it", async () => {
  const viewer = testEnv.authenticatedContext(VIEWER_ID);
  const owner = testEnv.authenticatedContext(OWNER_ID);

  await assertSucceeds(set(sessionRef(viewer), validSession()));
  await assertSucceeds(
      get(ref(owner.database(), `camera_viewers/${ROOM_ID}/${OWNER_ID}`)),
  );
});

test("viewer identities are hidden from other room users", async () => {
  const viewer = testEnv.authenticatedContext(VIEWER_ID);
  const otherUser = testEnv.authenticatedContext("other-user");

  await assertSucceeds(set(sessionRef(viewer), validSession()));
  await assertFails(
      get(
          ref(
              otherUser.database(),
              `camera_viewers/${ROOM_ID}/${OWNER_ID}`,
          ),
      ),
  );
});

test("users cannot write viewer sessions for another identity", async () => {
  const otherUser = testEnv.authenticatedContext("other-user");

  await assertFails(set(sessionRef(otherUser), validSession()));
});

test("viewer cannot claim a camera in another room", async () => {
  const otherRoomId = "room-b";
  const viewer = testEnv.authenticatedContext(VIEWER_ID);
  const otherRoomRef = ref(
      viewer.database(),
      `camera_viewers/${otherRoomId}/${OWNER_ID}/${VIEWER_ID}/${SESSION_ID}`,
  );

  await assertFails(set(otherRoomRef, validSession()));
});

test("viewer session rejects extra or mismatched fields", async () => {
  const viewer = testEnv.authenticatedContext(VIEWER_ID);

  await assertFails(
      set(sessionRef(viewer), {
        ...validSession(),
        viewer_id: "other-user",
      }),
  );
  await assertFails(
      set(sessionRef(viewer), {
        ...validSession(),
        unexpected: true,
      }),
  );
});
