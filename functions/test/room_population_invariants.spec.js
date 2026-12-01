"use strict";

const assert = require("node:assert/strict");
const {describe, it} = require("node:test");
const {
  getRoomPopulationViolations,
  normalizeRoomPopulation,
} = require("../scripts/room-population-invariants");

function participant(id, data) {
  return {
    id,
    data: () => data,
  };
}

describe("room population invariants", () => {
  it("normalizes duplicates, overlap, count, and participant avatars", () => {
    const normalized = normalizeRoomPopulation(
      {
        stageUserIds: ["speaker-1", "speaker-1"],
        audienceUserIds: ["speaker-1", "listener-1", "listener-1"],
        participantAvatarUrlsById: {
          "stale-user": "stale.png",
          "listener-1": "old.png",
        },
        memberCount: 99,
      },
      [
        participant("speaker-1", {
          userId: "speaker-1",
          photoUrl: "speaker.png",
        }),
        participant("listener-1", {
          userId: "listener-1",
          photoUrl: "listener.png",
        }),
      ],
    );

    assert.deepEqual(normalized, {
      stageUserIds: ["speaker-1"],
      audienceUserIds: ["listener-1"],
      participantAvatarUrlsById: {
        "listener-1": "listener.png",
        "speaker-1": "speaker.png",
      },
      memberCount: 2,
    });
  });

  it("reports every hardened population violation", () => {
    const rules = getRoomPopulationViolations({
      stageUserIds: ["user-1", "user-1"],
      audienceUserIds: ["user-1"],
      stageUserAvatarUrls: ["one.png", "two.png"],
      audienceUserAvatarUrls: ["one.png"],
      participantAvatarUrlsById: {
        "inactive-user": "inactive.png",
      },
      memberCount: 8,
    }).map((violation) => violation.rule);

    assert.deepEqual(rules, [
      "stageUserIds_not_unique_non_empty_strings",
      "stage_audience_overlap",
      "memberCount_mismatch",
      "avatar_map_contains_inactive_user",
      "legacy_positional_avatar_arrays_not_empty",
    ]);
  });

  it("accepts empty legacy arrays as rolling-client tombstones", () => {
    const violations = getRoomPopulationViolations({
      stageUserIds: [],
      audienceUserIds: ["listener-1"],
      stageUserAvatarUrls: [],
      audienceUserAvatarUrls: [],
      participantAvatarUrlsById: {},
      memberCount: 1,
    });

    assert.deepEqual(violations, []);
  });
});
