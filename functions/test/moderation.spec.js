const assert = require("node:assert/strict");
const {describe, it} = require("node:test");

const functionsIndex = require("../index");

const {
  classifyModerationText,
  buildModerationReviewPayload,
  retryBlockCleanup,
} = functionsIndex.__testing;

describe("moderation classification helpers", () => {
  it("classifyModerationText flags high-risk report content", () => {
    const result = classifyModerationText(
        "User made violent threat",
        "They said they would use a weapon and extort coins.",
    );

    assert.equal(result.riskLevel, "high");
    assert.equal(result.needsManualReview, true);
    assert.ok(result.score >= 3);
    assert.ok(result.matchedTerms.includes("threat"));
  });

  it("classifyModerationText returns low risk for neutral content", () => {
    const result = classifyModerationText(
        "Audio quality issue",
        "Connection dropped twice in room.",
    );

    assert.equal(result.riskLevel, "low");
    assert.equal(result.needsManualReview, false);
    assert.equal(result.score, 0);
  });

  it("buildModerationReviewPayload creates moderationReview metadata", () => {
    const payload = buildModerationReviewPayload({
      reason: "Possible spam account",
      details: "Repeated bot-like invites every minute",
    });

    assert.equal(payload.moderationReview.riskLevel, "medium");
    assert.equal(payload.moderationReview.classifierVersion, "v1-baseline");
    assert.equal(typeof payload.moderationReview.classifiedAt, "string");
    assert.ok(Array.isArray(payload.moderationReview.matchedTerms));
  });
});

describe("block enforcement cleanup retry", () => {
  it("retries transient cleanup failures with bounded backoff", async () => {
    let attempts = 0;
    const delays = [];
    await retryBlockCleanup(async () => {
      attempts += 1;
      if (attempts < 3) {
        const error = new Error("Firestore unavailable");
        error.code = "unavailable";
        throw error;
      }
    }, {
      trigger: "test",
      conversationId: "conversation-1",
    }, {
      sleep: async (delay) => delays.push(delay),
    });

    assert.equal(attempts, 3);
    assert.deepEqual(delays, [100, 200]);
  });

  it("does not retry non-transient cleanup failures", async () => {
    let attempts = 0;
    await assert.rejects(
        retryBlockCleanup(async () => {
          attempts += 1;
          const error = new Error("Permission denied");
          error.code = "permission-denied";
          throw error;
        }, {
          trigger: "test",
          conversationId: "conversation-2",
        }, {
          sleep: async () => {
            throw new Error("sleep should not run");
          },
        }),
        /Permission denied/,
    );
    assert.equal(attempts, 1);
  });
});
