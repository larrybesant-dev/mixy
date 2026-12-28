const assert = require("node:assert/strict");
const test = require("node:test");
const admin = require("firebase-admin");

const {buildPublicRoomFeedDto} = require("../index").__testing;

test("public room feed DTO exposes only allowlisted discovery fields", () => {
  const createdAt = admin.firestore.Timestamp.fromMillis(1700000000000);
  const scheduledAt = admin.firestore.Timestamp.fromMillis(1700003600000);
  const roomData = {
    name: "Neon Lounge",
    description: "Public room description",
    hostId: "host-public-id",
    hostUsername: "Host Name",
    hostAvatarUrl: "https://example.test/host.png",
    thumbnailUrl: "https://example.test/room.png",
    isLive: true,
    category: "lounge",
    tags: ["music", " social ", 42],
    isLocked: false,
    allowGuestAccess: true,
    isAdult: false,
    isTestRoom: false,
    subscriberOnly: false,
    createdAt,
    scheduledAt,
    ownerId: "private-owner-id",
    adminUserIds: ["admin-1"],
    coHosts: ["cohost-1"],
    stageUserIds: ["speaker-1"],
    audienceUserIds: ["listener-1"],
    stageUserAvatarUrls: ["https://example.test/speaker.png"],
    audienceUserAvatarUrls: ["https://example.test/listener.png"],
    participantAvatarUrlsById: {
      "listener-1": "https://example.test/listener.png",
    },
    rules: "Internal moderation notes",
    privateNotes: "must never leave the server",
  };

  const dto = buildPublicRoomFeedDto("room-public", roomData, 3);

  assert.deepEqual(Object.keys(dto).sort(), [
    "activeParticipantCount",
    "allowGuestAccess",
    "category",
    "createdAt",
    "description",
    "hostAvatarUrl",
    "hostId",
    "hostUsername",
    "id",
    "isAdult",
    "isLive",
    "isLocked",
    "isTestRoom",
    "memberCount",
    "name",
    "scheduledAt",
    "subscriberOnly",
    "tags",
    "thumbnailUrl",
    "updatedAt",
  ]);
  assert.equal(dto.id, "room-public");
  assert.equal(dto.activeParticipantCount, 3);
  assert.equal(dto.memberCount, 3);
  assert.equal(dto.createdAt, 1700000000000);
  assert.equal(dto.scheduledAt, 1700003600000);
  assert.deepEqual(dto.tags, ["music", "social"]);

  for (const forbiddenField of [
    "ownerId",
    "adminUserIds",
    "coHosts",
    "stageUserIds",
    "audienceUserIds",
    "stageUserAvatarUrls",
    "audienceUserAvatarUrls",
    "participantAvatarUrlsById",
    "rules",
    "privateNotes",
  ]) {
    assert.equal(
      Object.prototype.hasOwnProperty.call(dto, forbiddenField),
      false,
      `unexpected public feed field: ${forbiddenField}`,
    );
  }
});
