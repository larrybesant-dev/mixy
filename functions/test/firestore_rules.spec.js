const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {
  after,
  before,
  beforeEach,
  describe,
  it,
} = require("node:test");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const {
  Timestamp,
  collection,
  collectionGroup,
  deleteField,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} = require("firebase/firestore");

const rules = fs.readFileSync(
  path.resolve(__dirname, "..", "..", "firestore.rules"),
  "utf8",
);

function getFirestoreHostAndPort() {
  const raw = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";
  const [host, portText] = raw.split(":");
  return {
    host: host || "127.0.0.1",
    port: Number(portText || 8080),
  };
}

let testEnv;

before(async () => {
  const {host, port} = getFirestoreHostAndPort();
  testEnv = await initializeTestEnvironment({
    projectId: "mixvy-rules-test",
    firestore: {
      host,
      port,
      rules,
    },
  });
});

after(async () => {
  await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, "posts", "post-1"), {
      authorId: "author-1",
      commentCount: 0,
      createdAt: Timestamp.now(),
    });

    await setDoc(doc(db, "presence", "user-1"), {
      isOnline: true,
      status: "online",
      lastSeen: Timestamp.now(),
    });

    await setDoc(doc(db, "speed_dating_queue", "user-1"), {
      uid: "user-1",
      matched: false,
      joinedAt: Timestamp.now(),
    });

    await setDoc(doc(db, "speed_dating_sessions", "session-1"), {
      participantIds: ["user-1", "user-2"],
      active: true,
      createdAt: Timestamp.now(),
      expiresAt: Timestamp.now(),
    });

    await setDoc(doc(db, "posts", "post-1", "comments", "comment-1"), {
      authorId: "author-1",
      authorName: "Author",
      text: "seed comment",
      createdAt: Timestamp.now(),
    });

    await setDoc(doc(db, "users", "user-1"), {
      uid: "user-1",
      username: "user-1",
      email: "user-1@example.com",
      bio: "hello",
      isPrivate: false,
      updatedAt: Timestamp.now(),
    });
  });
});

describe("firestore rules", () => {
  const validDatingPreferences = {
    lookingFor: ["Woman"],
    minAge: 21,
    maxAge: 40,
    maxDistanceKm: 25,
    distanceUnit: "km",
    race: null,
    sexuality: null,
    preferredRaces: [],
    preferredSexualities: [],
    latitude: 40.71,
    longitude: -74.01,
    updatedAt: Timestamp.now(),
  };

  it("allows users to update a bounded messenger status only for themselves", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(updateDoc(doc(selfDb, "users", "user-1"), {
      statusMessage: "Available to chat",
      messengerStatus: "away",
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(otherDb, "users", "user-1"), {
      statusMessage: "Changed by someone else",
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(selfDb, "users", "user-1"), {
      statusMessage: "x".repeat(81),
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(selfDb, "users", "user-1"), {
      messengerStatus: "invisible",
      updatedAt: serverTimestamp(),
    }));
  });

  it("allows owners to manage valid dating preferences only", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();
    const datingRef = doc(selfDb, "users", "user-1", "private", "dating");

    await assertSucceeds(setDoc(datingRef, validDatingPreferences));
    await assertSucceeds(getDoc(datingRef));
    await assertFails(
      getDoc(doc(otherDb, "users", "user-1", "private", "dating")),
    );
    await assertSucceeds(deleteDoc(datingRef));
  });

  it("rejects malformed or unexpected private dating data", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const datingRef = doc(selfDb, "users", "user-1", "private", "dating");

    await assertFails(setDoc(datingRef, {
      ...validDatingPreferences,
      minAge: 17,
    }));
    await assertFails(setDoc(datingRef, {
      ...validDatingPreferences,
      latitude: 91,
    }));
    await assertFails(setDoc(datingRef, {
      ...validDatingPreferences,
      race: "not-allowed",
    }));
    await assertFails(setDoc(datingRef, {
      ...validDatingPreferences,
      publicLocation: "New York",
    }));
    await assertFails(setDoc(
      doc(selfDb, "users", "user-1", "private", "unexpected"),
      {value: true},
    ));
  });

  it("allows signed-in users to read top-level presence and only self to write", async () => {
    const viewerDb = testEnv.authenticatedContext("viewer-1").firestore();
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(getDoc(doc(viewerDb, "presence", "user-1")));
    await assertSucceeds(setDoc(doc(selfDb, "presence", "user-1"), {
      isOnline: false,
      status: "offline",
      lastSeen: Timestamp.now(),
      inRoom: null,
    }));
    await assertFails(setDoc(doc(otherDb, "presence", "user-1"), {
      isOnline: false,
      status: "offline",
      lastSeen: Timestamp.now(),
    }));
  });

  it("allows only self to read queue entries and blocks direct client queue writes", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(getDoc(doc(selfDb, "speed_dating_queue", "user-1")));
    await assertFails(getDoc(doc(otherDb, "speed_dating_queue", "user-1")));
    await assertFails(setDoc(doc(selfDb, "speed_dating_queue", "user-1"), {
      uid: "user-1",
      matched: false,
      joinedAt: Timestamp.now(),
    }));
  });

  it("allows session reads only to participants", async () => {
    const participantDb = testEnv.authenticatedContext("user-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("user-3").firestore();

    await assertSucceeds(getDoc(doc(participantDb, "speed_dating_sessions", "session-1")));
    await assertFails(getDoc(doc(outsiderDb, "speed_dating_sessions", "session-1")));
  });

  it("allows signed-in users to create comments but blocks non-authors from mutating post counters", async () => {
    const commenterDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(collection(commenterDb, "posts", "post-1", "comments")), {
      authorId: "user-2",
      authorName: "Commenter",
      content: "First!",
      createdAt: Timestamp.now(),
    }));

    await assertFails(updateDoc(doc(commenterDb, "posts", "post-1"), {
      commentCount: 1,
    }));
  });

  it("allows authors to delete their own comments and blocks others", async () => {
    const authorDb = testEnv.authenticatedContext("author-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertFails(deleteDoc(doc(otherDb, "posts", "post-1", "comments", "comment-1")));
    await assertSucceeds(deleteDoc(doc(authorDb, "posts", "post-1", "comments", "comment-1")));
  });

  it("blocks anonymous users from protected reads", async () => {
    const anonDb = testEnv.unauthenticatedContext().firestore();

    await assertFails(getDoc(doc(anonDb, "presence", "user-1")));
    await assertFails(getDoc(doc(anonDb, "speed_dating_sessions", "session-1")));
  });

  it("blocks direct client writes to transactions even when senderId matches auth", async () => {
    const senderDb = testEnv.authenticatedContext("user-1").firestore();

    await assertFails(setDoc(doc(senderDb, "transactions", "tx-user-1"), {
      senderId: "user-1",
      receiverId: "user-2",
      participants: ["user-1", "user-2"],
      amount: 5,
      status: "sent",
      timestamp: Timestamp.now(),
    }));
  });

  it("keeps creator subscription state server-authoritative", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "creator_subscription_settings", "creator-1"), {
        creatorId: "creator-1",
        enabled: true,
        monthlyPriceCents: 499,
        currency: "usd",
      });
      await setDoc(doc(db, "creator_subscriptions", "subscriber-1_creator-1"), {
        subscriberId: "subscriber-1",
        creatorId: "creator-1",
        status: "active",
      });
    });

    const creatorDb = testEnv.authenticatedContext("creator-1").firestore();
    const subscriberDb = testEnv.authenticatedContext("subscriber-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("outsider-1").firestore();

    await assertSucceeds(
      getDoc(doc(creatorDb, "creator_subscription_settings", "creator-1")),
    );
    await assertFails(
      getDoc(doc(outsiderDb, "creator_subscription_settings", "creator-1")),
    );
    await assertSucceeds(
      getDoc(
        doc(creatorDb, "creator_subscriptions", "subscriber-1_creator-1"),
      ),
    );
    await assertSucceeds(
      getDoc(
        doc(subscriberDb, "creator_subscriptions", "subscriber-1_creator-1"),
      ),
    );
    await assertFails(
      getDoc(
        doc(outsiderDb, "creator_subscriptions", "subscriber-1_creator-1"),
      ),
    );
    await assertFails(
      setDoc(doc(creatorDb, "creator_subscription_settings", "creator-1"), {
        creatorId: "creator-1",
        enabled: false,
        monthlyPriceCents: 299,
        currency: "usd",
      }),
    );
    await assertFails(
      updateDoc(
        doc(
          subscriberDb,
          "creator_subscriptions",
          "subscriber-1_creator-1",
        ),
        {status: "canceled"},
      ),
    );
    await assertFails(
      getDoc(doc(creatorDb, "stripe_webhook_failures", "evt_private")),
    );
    await assertFails(
      setDoc(doc(creatorDb, "stripe_webhook_failures", "evt_private"), {
        eventId: "evt_private",
        status: "pending",
      }),
    );
    await assertFails(
      getDoc(doc(creatorDb, "stripe_operation_failures", "op_private")),
    );
  });

  it("keeps subscriber-only updates and reports behind callable functions", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "creator_subscriber_updates", "update-1"), {
        creatorId: "creator-1",
        text: "Private update",
        createdAt: Timestamp.now(),
      });
      await setDoc(doc(db, "creator_subscriber_update_reports", "report-1"), {
        updateId: "update-1",
        reporterId: "subscriber-1",
        reason: "inappropriate_content",
        createdAt: Timestamp.now(),
      });
    });

    const creatorDb = testEnv.authenticatedContext("creator-1").firestore();
    const subscriberDb = testEnv.authenticatedContext("subscriber-1").firestore();

    await assertFails(
      getDoc(doc(creatorDb, "creator_subscriber_updates", "update-1")),
    );
    await assertFails(
      setDoc(doc(creatorDb, "creator_subscriber_updates", "update-2"), {
        creatorId: "creator-1",
        text: "Client-authored update",
        createdAt: Timestamp.now(),
      }),
    );
    await assertFails(
      setDoc(
        doc(subscriberDb, "creator_subscriber_update_reports", "report-2"),
        {
          updateId: "update-1",
          reporterId: "subscriber-1",
          reason: "inappropriate_content",
          createdAt: Timestamp.now(),
        },
      ),
    );
  });

  it("allows only active subscribers to join subscriber lounges", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "subscriber-room"), {
        hostId: "creator-1",
        ownerId: "creator-1",
        name: "Members lounge",
        isLive: true,
        isAdult: true,
        subscriberOnly: true,
        creatorId: "creator-1",
        audienceUserIds: ["creator-1"],
        stageUserIds: [],
        memberCount: 1,
      });
      await setDoc(
        doc(db, "creator_subscriptions", "subscriber-1_creator-1"),
        {
          subscriberId: "subscriber-1",
          creatorId: "creator-1",
          status: "active",
          terminal: false,
        },
      );
    });

    const subscriberDb = testEnv.authenticatedContext("subscriber-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("outsider-1").firestore();

    await assertSucceeds(
      setDoc(
        doc(
          subscriberDb,
          "rooms",
          "subscriber-room",
          "participants",
          "subscriber-1",
        ),
        {
          userId: "subscriber-1",
          role: "audience",
          joinedAt: Timestamp.now(),
        },
      ),
    );
    await assertFails(
      setDoc(
        doc(
          outsiderDb,
          "rooms",
          "subscriber-room",
          "participants",
          "outsider-1",
        ),
        {
          userId: "outsider-1",
          role: "audience",
          joinedAt: Timestamp.now(),
        },
      ),
    );
  });

  it("blocks direct client writes to room speakers while still allowing participant reads", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-1"), {
        hostId: "host-1",
        ownerId: "host-1",
        isLocked: false,
      });
      await setDoc(doc(db, "rooms", "room-1", "participants", "user-1"), {
        userId: "user-1",
        role: "member",
      });
      await setDoc(doc(db, "rooms", "room-1", "speakers", "host-1"), {
        userId: "host-1",
        role: "speaker",
      });
    });

    const participantDb = testEnv.authenticatedContext("user-1").firestore();

    await assertSucceeds(getDoc(doc(participantDb, "rooms", "room-1", "speakers", "host-1")));
    await assertFails(setDoc(doc(participantDb, "rooms", "room-1", "speakers", "user-1"), {
      userId: "user-1",
      role: "speaker",
      joinedAt: Timestamp.now(),
    }));
  });

  it("allows authenticated follow edge writes only on the caller-owned follower/following docs", async () => {
    const followerDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-3").firestore();

    await assertSucceeds(setDoc(doc(followerDb, "users", "user-1", "following", "user-2"), {
      followedAt: Timestamp.now(),
    }));
    await assertSucceeds(setDoc(doc(followerDb, "users", "user-2", "followers", "user-1"), {
      followedAt: Timestamp.now(),
    }));

    await assertFails(setDoc(doc(otherDb, "users", "user-1", "following", "user-2"), {
      followedAt: Timestamp.now(),
    }));
    await assertFails(setDoc(doc(otherDb, "users", "user-2", "followers", "user-1"), {
      followedAt: Timestamp.now(),
    }));
  });

  it("allows room message writes only for participants and blocks non-participants", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-chat-1"), {
        hostId: "host-1",
        ownerId: "host-1",
        isLocked: false,
      });
      await setDoc(doc(db, "rooms", "room-chat-1", "participants", "user-1"), {
        userId: "user-1",
        role: "member",
      });
    });

    const senderDb = testEnv.authenticatedContext("user-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(senderDb, "rooms", "room-chat-1", "messages", "message-1"), {
      id: "message-1",
      senderId: "user-1",
      roomId: "room-chat-1",
      content: "hello room",
      createdAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(outsiderDb, "rooms", "room-chat-1", "messages", "message-unauthorized"), {
      id: "message-unauthorized",
      senderId: "user-2",
      roomId: "room-chat-1",
      content: "not in participants",
      createdAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(senderDb, "rooms", "room-chat-1", "messages", "message-2"), {
      id: "message-2",
      senderId: "user-1",
      roomId: "other-room",
      content: "wrong room",
      createdAt: serverTimestamp(),
    }));
  });

  it("allows room whispers only between the selected participants", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-whisper-1"), {
        hostId: "host-1",
        ownerId: "host-1",
        isLocked: false,
      });
      await setDoc(doc(db, "rooms", "room-whisper-1", "participants", "user-1"), {
        userId: "user-1",
        role: "audience",
      });
      await setDoc(doc(db, "rooms", "room-whisper-1", "participants", "user-2"), {
        userId: "user-2",
        role: "audience",
      });
      await setDoc(doc(db, "rooms", "room-whisper-1", "participants", "user-3"), {
        userId: "user-3",
        role: "audience",
      });
      await setDoc(doc(db, "rooms", "room-whisper-1", "participants", "user-4"), {
        userId: "user-4",
        role: "moderator",
      });
    });

    const senderDb = testEnv.authenticatedContext("user-1").firestore();
    const recipientDb = testEnv.authenticatedContext("user-2").firestore();
    const outsiderDb = testEnv.authenticatedContext("user-3").firestore();
    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const moderatorDb = testEnv.authenticatedContext("user-4").firestore();
    const whisperPath = [
      "rooms",
      "room-whisper-1",
      "whispers",
      "whisper-1",
    ];
    const whisper = {
      id: "whisper-1",
      roomId: "room-whisper-1",
      senderId: "user-1",
      senderName: "User 1",
      recipientId: "user-2",
      recipientName: "User 2",
      participantIds: ["user-1", "user-2"],
      content: "private hello",
      createdAt: serverTimestamp(),
      clientSentAt: Timestamp.now(),
    };

    await assertSucceeds(setDoc(doc(senderDb, ...whisperPath), whisper));
    await assertSucceeds(getDoc(doc(senderDb, ...whisperPath)));
    await assertSucceeds(getDoc(doc(recipientDb, ...whisperPath)));
    await assertFails(getDoc(doc(outsiderDb, ...whisperPath)));
    await assertFails(getDoc(doc(hostDb, ...whisperPath)));
    await assertFails(getDoc(doc(moderatorDb, ...whisperPath)));
    await assertSucceeds(getDocs(query(
      collection(senderDb, "rooms", "room-whisper-1", "whispers"),
      where("participantIds", "array-contains", "user-1"),
      limit(100),
    )));
    await assertSucceeds(getDocs(query(
      collection(recipientDb, "rooms", "room-whisper-1", "whispers"),
      where("participantIds", "array-contains", "user-2"),
      limit(100),
    )));
    await assertFails(getDocs(query(
      collection(outsiderDb, "rooms", "room-whisper-1", "whispers"),
      where("participantIds", "array-contains", "user-1"),
      limit(100),
    )));
    await assertFails(setDoc(
      doc(senderDb, "rooms", "room-whisper-1", "whispers", "forged-recipient"),
      {
        ...whisper,
        id: "forged-recipient",
        recipientId: "user-2",
        participantIds: ["user-1", "user-3"],
      },
    ));
    await assertFails(setDoc(
      doc(senderDb, "rooms", "room-whisper-1", "whispers", "forged-list"),
      {
        ...whisper,
        id: "forged-list",
        participantIds: ["user-1", "user-2", "host-1"],
      },
    ));
    await assertFails(updateDoc(doc(senderDb, ...whisperPath), {
      content: "changed",
    }));
    await assertFails(deleteDoc(doc(recipientDb, ...whisperPath)));
  });

  it("enforces canonical follows edge writes", async () => {
    const followerDb = testEnv.authenticatedContext("user-1").firestore();

    await assertSucceeds(setDoc(doc(followerDb, "follows", "user-1_user-2"), {
      followerUserId: "user-1",
      followedUserId: "user-2",
      createdAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(followerDb, "follows", "wrong-id"), {
      followerUserId: "user-1",
      followedUserId: "user-2",
      createdAt: serverTimestamp(),
    }));
  });

  it("allows only self profile identity updates and blocks non-whitelisted fields", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(updateDoc(doc(selfDb, "users", "user-1"), {
      bio: "updated bio",
      updatedAt: Timestamp.now(),
    }));

    await assertFails(updateDoc(doc(otherDb, "users", "user-1"), {
      bio: "malicious write",
      updatedAt: Timestamp.now(),
    }));

    await assertFails(updateDoc(doc(selfDb, "users", "user-1"), {
      membershipLevel: "vip",
    }));
  });

  it("enforces constrained conversation creation payload", async () => {
    const userDb = testEnv.authenticatedContext("user-1").firestore();

    await assertSucceeds(setDoc(doc(userDb, "conversations", "conv-1"), {
      type: "direct",
      participantIds: ["user-1", "user-2"],
      participantNames: {
        "user-1": "User 1",
        "user-2": "User 2",
      },
      createdAt: serverTimestamp(),
      lastReadAt: {
        "user-1": serverTimestamp(),
        "user-2": serverTimestamp(),
      },
      isArchived: false,
      status: "active",
    }));

    await assertFails(setDoc(doc(userDb, "conversations", "conv-invalid"), {
      type: "direct",
      participantIds: ["user-1", "user-2"],
      participantNames: {
        "user-1": "User 1",
        "user-2": "User 2",
      },
      createdAt: serverTimestamp(),
      lastReadAt: {
        "user-1": serverTimestamp(),
        "user-2": serverTimestamp(),
      },
      isArchived: false,
      status: "active",
      injected: true,
    }));
  });

  it("allows participants to list their conversations", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "conversations", "conv-user-1"), {
        type: "direct",
        participantIds: ["user-1", "user-2"],
        createdAt: Timestamp.now(),
        lastMessageAt: Timestamp.now(),
        isArchived: false,
        status: "active",
      });
      await setDoc(doc(db, "conversations", "conv-other"), {
        type: "direct",
        participantIds: ["user-2", "user-3"],
        createdAt: Timestamp.now(),
        lastMessageAt: Timestamp.now(),
        isArchived: false,
        status: "active",
      });
    });

    const userDb = testEnv.authenticatedContext("user-1").firestore();
    const conversationsQuery = query(
      collection(userDb, "conversations"),
      where("participantIds", "array-contains", "user-1"),
      orderBy("lastMessageAt", "desc"),
      limit(50),
    );

    const snapshot = await assertSucceeds(getDocs(conversationsQuery));
    assert.deepEqual(snapshot.docs.map((entry) => entry.id), ["conv-user-1"]);
  });

  it("allows normal and buzz conversation messages only", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), "conversations", "conv-buzz"), {
        type: "direct",
        participantIds: ["user-1", "user-2"],
        createdAt: Timestamp.now(),
        isArchived: false,
        status: "active",
      });
    });

    const userDb = testEnv.authenticatedContext("user-1").firestore();
    const message = {
      conversationId: "conv-buzz",
      senderId: "user-1",
      senderName: "User 1",
      senderAvatarUrl: null,
      content: "BUZZ!",
      clientMessageId: "client-message-1",
      createdAt: serverTimestamp(),
      clientSentAt: Timestamp.now(),
      expiresAt: Timestamp.fromDate(
        new Date(Date.now() + 90 * 24 * 60 * 60 * 1000),
      ),
      isDeleted: false,
      readBy: ["user-1"],
    };

    await assertSucceeds(setDoc(
      doc(userDb, "conversations", "conv-buzz", "messages", "normal"),
      {...message, type: "normal"},
    ));
    await assertSucceeds(setDoc(
      doc(userDb, "conversations", "conv-buzz", "messages", "buzz"),
      {...message, clientMessageId: "client-message-2", type: "buzz"},
    ));
    await assertFails(setDoc(
      doc(userDb, "conversations", "conv-buzz", "messages", "invalid"),
      {...message, clientMessageId: "client-message-3", type: "shake_forever"},
    ));
  });

  it("enforces post creation identity and blocks guest writes", async () => {
    const authorDb = testEnv.authenticatedContext("user-1").firestore();
    const guestDb = testEnv.unauthenticatedContext().firestore();

    await assertSucceeds(setDoc(doc(authorDb, "posts", "post-cap-1"), {
      authorId: "user-1",
      content: "hello",
      createdAt: serverTimestamp(),
      likeCount: 0,
      commentCount: 0,
      shareCount: 0,
      likes: [],
    }));

    await assertSucceeds(setDoc(doc(authorDb, "posts", "post-cap-photo"), {
      authorId: "user-1",
      content: "",
      imageUrl: "https://example.test/photo.jpg",
      videoUrl: null,
      createdAt: serverTimestamp(),
      likeCount: 0,
      commentCount: 0,
      shareCount: 0,
      likes: [],
    }));

    await assertFails(setDoc(doc(authorDb, "posts", "post-cap-empty"), {
      authorId: "user-1",
      content: "",
      imageUrl: null,
      videoUrl: null,
      createdAt: serverTimestamp(),
      likeCount: 0,
      commentCount: 0,
      shareCount: 0,
      likes: [],
    }));

    await assertFails(setDoc(doc(authorDb, "posts", "post-cap-spoof"), {
      authorId: "user-2",
      content: "spoof",
      createdAt: serverTimestamp(),
      likeCount: 0,
      commentCount: 0,
      shareCount: 0,
      likes: [],
    }));

    await assertFails(setDoc(doc(guestDb, "posts", "post-cap-guest"), {
      authorId: "guest",
      content: "guest",
      createdAt: serverTimestamp(),
      likeCount: 0,
      commentCount: 0,
      shareCount: 0,
      likes: [],
    }));
  });

  it("enforces story creation identity and blocks forged userId", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "users", "user-1", "stories", "story-1"), {
      userId: "user-1",
      text: "story",
      createdAt: serverTimestamp(),
      expiresAt: Timestamp.fromDate(new Date(Date.now() + 24 * 60 * 60 * 1000)),
      viewedBy: ["user-1"],
      isDeleted: false,
    }));

    await assertFails(setDoc(doc(selfDb, "users", "user-1", "stories", "story-spoof"), {
      userId: "user-2",
      text: "spoofed",
      createdAt: serverTimestamp(),
      expiresAt: Timestamp.fromDate(new Date(Date.now() + 24 * 60 * 60 * 1000)),
      viewedBy: ["user-1"],
      isDeleted: false,
    }));

    await assertFails(setDoc(doc(otherDb, "users", "user-1", "stories", "story-cross-user"), {
      userId: "user-1",
      text: "cross write",
      createdAt: serverTimestamp(),
      expiresAt: Timestamp.fromDate(new Date(Date.now() + 24 * 60 * 60 * 1000)),
      viewedBy: ["user-1"],
      isDeleted: false,
    }));
  });

  it("enforces inviteToRoom capability on room_invite notifications", async () => {
    const inviterDb = testEnv.authenticatedContext("user-1").firestore();
    const guestDb = testEnv.unauthenticatedContext().firestore();

    // Valid: authenticated user inviting a friend (actorId == uid).
    await assertSucceeds(setDoc(doc(inviterDb, "notifications", "notif-invite-ok"), {
      userId: "user-2",
      actorId: "user-1",
      type: "room_invite",
      content: "user-1 invited you to join a room",
      roomId: "room-1",
      isRead: false,
      createdAt: serverTimestamp(),
    }));

    // Blocked: guest (unauthenticated) cannot send a room invite.
    await assertFails(setDoc(doc(guestDb, "notifications", "notif-invite-guest"), {
      userId: "user-2",
      actorId: "guest",
      type: "room_invite",
      content: "guest trying to invite",
      roomId: "room-1",
      isRead: false,
      createdAt: serverTimestamp(),
    }));

    // Blocked: spoofed actorId — inviter claims to be a different user.
    await assertFails(setDoc(doc(inviterDb, "notifications", "notif-invite-spoof"), {
      userId: "user-3",
      actorId: "user-99",
      type: "room_invite",
      content: "spoofed invite",
      roomId: "room-1",
      isRead: false,
      createdAt: serverTimestamp(),
    }));

    // Allowed: non-room_invite notifications are unaffected by the capability check.
    await assertSucceeds(setDoc(doc(inviterDb, "notifications", "notif-follow-ok"), {
      userId: "user-2",
      actorId: "user-1",
      type: "follow",
      content: "user-1 followed you",
      isRead: false,
      createdAt: serverTimestamp(),
    }));
  });

  it("blocks participant spoof writes for other user IDs", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-participant-1"), {
        hostId: "host-1",
        ownerId: "host-1",
        isLocked: false,
      });
    });

    const userDb = testEnv.authenticatedContext("user-1").firestore();

    await assertFails(setDoc(doc(userDb, "rooms", "room-participant-1", "participants", "user-2"), {
      userId: "user-2",
      role: "audience",
      isBanned: false,
      isMuted: false,
    }));

    await assertFails(setDoc(doc(userDb, "rooms", "room-participant-1", "participants", "user-1"), {
      userId: "user-2",
      role: "audience",
      isBanned: false,
      isMuted: false,
    }));
  });

  it("enforces verification_requests contract for create and rejected-only delete", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "verification_requests", "user-1"), {
      userId: "user-1",
      reason: "I meet verification requirements",
      status: "pending",
      submittedAt: serverTimestamp(),
      reviewedAt: null,
      reviewNote: null,
    }));

    await assertFails(setDoc(doc(otherDb, "verification_requests", "user-1"), {
      userId: "user-1",
      reason: "spoof",
      status: "pending",
      submittedAt: serverTimestamp(),
      reviewedAt: null,
      reviewNote: null,
    }));

    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "verification_requests", "user-1"), {
        userId: "user-1",
        reason: "rejected sample",
        status: "rejected",
        submittedAt: Timestamp.now(),
        reviewedAt: Timestamp.now(),
        reviewNote: "needs updates",
      });
    });

    await assertSucceeds(deleteDoc(doc(selfDb, "verification_requests", "user-1")));
  });

  it("enforces room typing self-write only", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-typing-1"), {
        hostId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(db, "rooms", "room-typing-1", "participants", "user-1"), {
        userId: "user-1",
        role: "audience",
      });
    });

    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "rooms", "room-typing-1", "typing", "user-1"), {
      isTyping: true,
      updatedAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(otherDb, "rooms", "room-typing-1", "typing", "user-1"), {
      isTyping: true,
      updatedAt: serverTimestamp(),
    }));
  });

  it("denies room content reads to authenticated non-participants", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-private-content"), {
        hostId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-private-content",
          "participants",
          "member-1",
      ), {
        userId: "member-1",
        role: "audience",
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-private-content",
          "messages",
          "message-1",
      ), {
        senderId: "member-1",
        roomId: "room-private-content",
        content: "private",
        createdAt: Timestamp.now(),
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-private-content",
          "messages",
          "message-1",
          "reactions",
          "member-1",
      ), {
        userId: "member-1",
        emoji: "ok",
        timestamp: Timestamp.now(),
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-private-content",
          "typing",
          "member-1",
      ), {
        userId: "member-1",
        isTyping: true,
        updatedAt: Timestamp.now(),
      });
    });

    const memberDb = testEnv.authenticatedContext("member-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("outsider-1").firestore();
    const messagePath = [
      "rooms",
      "room-private-content",
      "messages",
      "message-1",
    ];

    await assertSucceeds(getDoc(doc(memberDb, ...messagePath)));
    await assertFails(getDoc(doc(outsiderDb, ...messagePath)));
    await assertFails(getDoc(doc(
        outsiderDb,
        ...messagePath,
        "reactions",
        "member-1",
    )));
    await assertFails(getDoc(doc(
        outsiderDb,
        "rooms",
        "room-private-content",
        "typing",
        "member-1",
    )));
  });

  it("denies outsider WebRTC session mutations and spoofed call creation", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-secure-webrtc"), {
        hostId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-secure-webrtc",
          "participants",
          "viewer-1",
      ), {
        userId: "viewer-1",
        role: "audience",
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-secure-webrtc",
          "participants",
          "broadcaster-1",
      ), {
        userId: "broadcaster-1",
        role: "host",
      });
      await setDoc(doc(db, "webrtc_sessions", "room-secure-webrtc"), {
        active: true,
        updatedAt: Timestamp.now(),
      });
      await setDoc(doc(db, "rooms", "room-secure-webrtc-create"), {
        hostId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(
          db,
          "rooms",
          "room-secure-webrtc-create",
          "participants",
          "viewer-1",
      ), {
        userId: "viewer-1",
        role: "audience",
      });
    });

    const outsiderDb = testEnv.authenticatedContext("outsider-1").firestore();
    const viewerDb = testEnv.authenticatedContext("viewer-1").firestore();
    const outsiderSessionRef = doc(
        outsiderDb,
        "webrtc_sessions",
        "room-secure-webrtc",
    );

    await assertFails(setDoc(doc(
        outsiderDb,
        "webrtc_sessions",
        "room-secure-webrtc-create",
    ), {
      active: true,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(outsiderSessionRef, {
      updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(outsiderSessionRef));
    await assertFails(setDoc(doc(
        viewerDb,
        "rooms",
        "room-secure-webrtc",
        "webrtc_calls",
        "spoofed-call",
    ), {
      viewerId: "viewer-1",
      broadcasterId: "broadcaster-1",
      viewerUid: 101,
      broadcasterUid: 202,
      offer: {type: "offer", sdp: "spoofed"},
      createdAt: serverTimestamp(),
    }));
  });

  it("enforces nested WebRTC ICE writes under webrtc_calls", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-webrtc-1"), {
        hostId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(db, "rooms", "room-webrtc-1", "participants", "viewer-1"), {
        userId: "viewer-1",
        role: "audience",
      });
      await setDoc(doc(db, "rooms", "room-webrtc-1", "participants", "broadcaster-1"), {
        userId: "broadcaster-1",
        role: "host",
      });
      await setDoc(doc(db, "rooms", "room-webrtc-1", "webrtc_calls", "call-1"), {
        viewerId: "viewer-1",
        broadcasterId: "broadcaster-1",
        viewerUid: 101,
        broadcasterUid: 202,
        offer: {type: "offer", sdp: "seed"},
        createdAt: Timestamp.now(),
      });
    });

    const viewerDb = testEnv.authenticatedContext("viewer-1").firestore();
    const broadcasterDb = testEnv.authenticatedContext("broadcaster-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("outsider-1").firestore();

    await assertSucceeds(setDoc(doc(
        viewerDb,
        "rooms",
        "room-webrtc-1",
        "webrtc_calls",
        "call-1",
        "viewer_ice",
        "ice-1",
    ), {
      candidate: "cand-a",
      sdpMid: "0",
      sdpMLineIndex: 0,
      createdAt: serverTimestamp(),
    }));

    await assertSucceeds(setDoc(doc(
        broadcasterDb,
        "rooms",
        "room-webrtc-1",
        "webrtc_calls",
        "call-1",
        "broadcaster_ice",
        "ice-2",
    ), {
      candidate: "cand-b",
      sdpMid: "0",
      sdpMLineIndex: 0,
      createdAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(
        outsiderDb,
        "rooms",
        "room-webrtc-1",
        "webrtc_calls",
        "call-1",
        "viewer_ice",
        "ice-3",
    ), {
      candidate: "cand-c",
      sdpMid: "0",
      sdpMLineIndex: 0,
      createdAt: serverTimestamp(),
    }));
  });

  it("enforces notifications actor trust and target-recipient model", async () => {
    const actorDb = testEnv.authenticatedContext("user-1").firestore();
    const spoofDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(actorDb, "notifications", "notif-p0-1"), {
      userId: "user-3",
      actorId: "user-1",
      type: "follow",
      content: "hello",
      isRead: false,
      createdAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(spoofDb, "notifications", "notif-p0-spoof"), {
      userId: "user-3",
      actorId: "user-1",
      type: "follow",
      content: "spoof",
      isRead: false,
      createdAt: serverTimestamp(),
    }));
  });

  it("enforces friend_links and friendships users[] actor ownership", async () => {
    const userDb = testEnv.authenticatedContext("user-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("user-3").firestore();

    await assertSucceeds(setDoc(doc(userDb, "friend_links", "u1_u2"), {
      users: ["user-1", "user-2"],
      status: "pending",
      requestedBy: "user-1",
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));

    await assertSucceeds(setDoc(doc(userDb, "friendships", "u1_u2"), {
      users: ["user-1", "user-2"],
      status: "pending",
      requestedBy: "user-1",
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(outsiderDb, "friend_links", "u1_u2_bad"), {
      users: ["user-1", "user-2"],
      status: "pending",
      requestedBy: "user-1",
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(outsiderDb, "friendships", "u1_u2_bad"), {
      users: ["user-1", "user-2"],
      status: "pending",
      requestedBy: "user-1",
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));
  });

  it("enforces profile_public and preferences self ownership", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "profile_public", "user-1"), {
      userId: "user-1",
      displayName: "User 1",
      updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(setDoc(doc(selfDb, "preferences", "user-1"), {
      userId: "user-1",
      language: "en",
      updatedAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(otherDb, "profile_public", "user-1"), {
      userId: "user-1",
      displayName: "spoof",
      updatedAt: serverTimestamp(),
    }));
    await assertFails(setDoc(doc(otherDb, "preferences", "user-1"), {
      userId: "user-1",
      language: "xx",
      updatedAt: serverTimestamp(),
    }));
  });

  it("allows the client profile fallback batch without server-managed email", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const batch = writeBatch(selfDb);

    batch.set(doc(selfDb, "users", "user-1"), {
      uid: "user-1",
      username: "Completed User",
      displayName: "Completed User",
      isComplete: true,
      updatedAt: serverTimestamp(),
    }, {merge: true});
    batch.set(doc(selfDb, "profile_public", "user-1"), {
      userId: "user-1",
      age: 30,
      location: "Chicago",
      relationshipStatus: "Single",
      galleryUrls: ["gallery.jpg"],
      interests: [],
      updatedAt: serverTimestamp(),
    }, {merge: true});
    batch.set(doc(selfDb, "preferences", "user-1"), {
      userId: "user-1",
      themeId: "midnight",
      updatedAt: serverTimestamp(),
    }, {merge: true});
    batch.set(doc(selfDb, "users", "user-1", "privacy", "settings"), {
      isPrivate: false,
      updatedAt: serverTimestamp(),
    }, {merge: true});
    batch.set(doc(selfDb, "users", "user-1", "adult_profile", "details"), {
      userId: "user-1",
      enabled: false,
      updatedAt: serverTimestamp(),
    }, {merge: true});

    await assertSucceeds(batch.commit());
    await assertFails(updateDoc(doc(selfDb, "users", "user-1"), {
      email: "changed@example.com",
      updatedAt: serverTimestamp(),
    }));
  });

  it("allows room host to create mod_log entries and denies non-host", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-mod-1"), {
        hostId: "host-1",
        isAdult: false,
      });
    });

    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const userDb = testEnv.authenticatedContext("user-1").firestore();

    await assertSucceeds(setDoc(doc(hostDb, "rooms", "room-mod-1", "mod_log", "entry-1"), {
      action: "mute",
      actorId: "host-1",
      ts: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(userDb, "rooms", "room-mod-1", "mod_log", "entry-2"), {
      action: "mute",
      actorId: "user-1",
      ts: serverTimestamp(),
    }));
  });

  it("enforces webrtc_peers self lifecycle and denies cross-user writes", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-peers-1"), {
        hostId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(db, "rooms", "room-peers-1", "participants", "user-1"), {
        userId: "user-1",
        role: "audience",
      });
      await setDoc(doc(db, "rooms", "room-peers-1", "participants", "user-2"), {
        userId: "user-2",
        role: "audience",
      });
    });

    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "rooms", "room-peers-1", "webrtc_peers", "user-1"), {
      uid: 101,
      isBroadcasting: false,
      cameraActive: false,
      joinedAt: serverTimestamp(),
      lastHeartbeatAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(otherDb, "rooms", "room-peers-1", "webrtc_peers", "user-1"), {
      uid: 202,
      isBroadcasting: false,
      cameraActive: false,
      joinedAt: serverTimestamp(),
      lastHeartbeatAt: serverTimestamp(),
    }));

    await assertSucceeds(deleteDoc(doc(selfDb, "rooms", "room-peers-1", "webrtc_peers", "user-1")));
  });

  it("enforces room delete host-or-admin only", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-delete-1"), {
        hostId: "host-1",
        isAdult: false,
      });
    });

    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const userDb = testEnv.authenticatedContext("user-1").firestore();
    const adminDb = testEnv.authenticatedContext("admin-1", {admin: true}).firestore();

    await assertFails(deleteDoc(doc(userDb, "rooms", "room-delete-1")));
    await assertSucceeds(deleteDoc(doc(hostDb, "rooms", "room-delete-1")));

    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-delete-2"), {
        hostId: "host-2",
        isAdult: false,
      });
    });

    await assertSucceeds(deleteDoc(doc(adminDb, "rooms", "room-delete-2")));
  });

  it("enforces cam_view_requests requester create and target resolve", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-cvr-1"), {hostId: "host-1", isAdult: false});
      await setDoc(doc(db, "rooms", "room-cvr-1", "participants", "user-1"), {userId: "user-1", role: "audience"});
      await setDoc(doc(db, "rooms", "room-cvr-1", "participants", "user-2"), {userId: "user-2", role: "audience"});
    });

    const requesterDb = testEnv.authenticatedContext("user-1").firestore();
    const targetDb = testEnv.authenticatedContext("user-2").firestore();
    const otherDb = testEnv.authenticatedContext("user-3").firestore();

    // Requester creates
    const reqRef = doc(requesterDb, "rooms", "room-cvr-1", "cam_view_requests", "req-1");
    await assertSucceeds(setDoc(reqRef, {
      id: "req-1", roomId: "room-cvr-1", requesterId: "user-1", targetId: "user-2",
      requesterName: "User1", requestKey: "user-1:user-2", status: "pending",
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));

    // Non-requester cannot create spoofing another's requesterId
    await assertFails(setDoc(doc(otherDb, "rooms", "room-cvr-1", "cam_view_requests", "req-bad"), {
      id: "req-bad", roomId: "room-cvr-1", requesterId: "user-1", targetId: "user-2",
      requesterName: "User3", requestKey: "user-1:user-2", status: "pending",
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));

    // Target resolves
    await assertSucceeds(updateDoc(doc(targetDb, "rooms", "room-cvr-1", "cam_view_requests", "req-1"), {
      status: "approved", resolvedAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));

    // Requester cannot resolve (wrong affectedKeys)
    await assertFails(updateDoc(doc(requesterDb, "rooms", "room-cvr-1", "cam_view_requests", "req-1"), {
      status: "denied", resolvedAt: serverTimestamp(), updatedAt: serverTimestamp(),
    }));
  });

  it("enforces mic_access_requests self create and host update", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-mic-1"), {hostId: "host-1", isAdult: false});
      await setDoc(doc(db, "rooms", "room-mic-1", "participants", "user-1"), {userId: "user-1", role: "audience"});
    });

    const userDb = testEnv.authenticatedContext("user-1").firestore();
    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    for (const queueName of ["mic_access_requests", "micQueue"]) {
      const requestRef = doc(
        userDb,
        "rooms",
        "room-mic-1",
        queueName,
        "mic-req-1",
      );
      const requestPayload = {
        id: "mic-req-1",
        roomId: "room-mic-1",
        requesterId: "user-1",
        hostId: "host-1",
        status: "pending",
        priority: 1,
        expiresAt: Timestamp.fromDate(new Date(Date.now() + 60000)),
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        requesterDisplayName: "User One",
        requesterAvatarUrl: null,
        requesterRankTier: 0,
        requesterDiamondLevel: 0,
        requestSource: "hand_raise",
      };

      // Self can create, cancel with expiresAt, and requeue the stable document.
      await assertSucceeds(setDoc(requestRef, requestPayload));
      await assertSucceeds(updateDoc(requestRef, {
        status: "cancelled",
        expiresAt: Timestamp.now(),
        updatedAt: serverTimestamp(),
      }));
      await assertSucceeds(setDoc(requestRef, {
        ...requestPayload,
        priority: 2,
        expiresAt: Timestamp.fromDate(new Date(Date.now() + 120000)),
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }, {merge: true}));

      // A pending requester may supersede, but cannot reprioritize themselves.
      await assertSucceeds(updateDoc(requestRef, {
        status: "superseded",
        expiresAt: Timestamp.now(),
        updatedAt: serverTimestamp(),
      }));
      await assertSucceeds(setDoc(requestRef, {
        ...requestPayload,
        priority: 3,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }, {merge: true}));
      await assertFails(updateDoc(requestRef, {
        priority: 0,
        updatedAt: serverTimestamp(),
      }));
      await assertFails(updateDoc(requestRef, {
        hostId: "attacker-1",
        updatedAt: serverTimestamp(),
      }));

      // Cannot spoof another user's requesterId.
      await assertFails(setDoc(doc(
        otherDb,
        "rooms",
        "room-mic-1",
        queueName,
        "mic-req-bad",
      ), {
        ...requestPayload,
        id: "mic-req-bad",
        requesterId: "user-1",
      }));

      // Host can update status.
      await assertSucceeds(updateDoc(doc(
        hostDb,
        "rooms",
        "room-mic-1",
        queueName,
        "mic-req-1",
      ), {
        status: "approved",
        updatedAt: serverTimestamp(),
      }));
    }
  });

  it("enforces room policies host-only write", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-pol-1"), {hostId: "host-1", isAdult: false});
    });

    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const userDb = testEnv.authenticatedContext("user-1").firestore();

    await assertSucceeds(setDoc(doc(hostDb, "rooms", "room-pol-1", "policies", "settings"), {
      allowChat: true, allowGifts: true, updatedAt: serverTimestamp(),
    }, {merge: true}));

    await assertFails(setDoc(doc(userDb, "rooms", "room-pol-1", "policies", "settings"), {
      allowChat: false,
    }, {merge: true}));
  });

  it("enforces room slots self-claim and delete", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-slots-1"), {hostId: "host-1", isAdult: false});
      await setDoc(doc(db, "rooms", "room-slots-1", "participants", "user-1"), {userId: "user-1", role: "audience"});
    });

    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    // Self can claim slot (set with own userId)
    const slotRef = doc(selfDb, "rooms", "room-slots-1", "slots", "1");
    await assertSucceeds(setDoc(slotRef, {userId: "user-1"}));

    // Another user cannot set userId of someone else
    await assertFails(setDoc(doc(otherDb, "rooms", "room-slots-1", "slots", "2"), {userId: "user-1"}));

    // Self can delete own slot
    await assertSucceeds(deleteDoc(slotRef));
  });

  it("enforces buzz_events participant self-send", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-buzz-1"), {hostId: "host-1", isAdult: false});
      await setDoc(doc(db, "rooms", "room-buzz-1", "participants", "user-1"), {userId: "user-1", role: "audience"});
    });

    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "rooms", "room-buzz-1", "buzz_events", "buzz-1"), {
      fromUserId: "user-1", toUserId: "host-1", sentAt: serverTimestamp(),
    }));

    // Cannot send on behalf of another user
    await assertFails(setDoc(doc(otherDb, "rooms", "room-buzz-1", "buzz_events", "buzz-2"), {
      fromUserId: "user-1", toUserId: "host-1", sentAt: serverTimestamp(),
    }));
  });

  it("enforces room message reactions participant self-write", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-react-1"), {hostId: "host-1", isAdult: false});
      await setDoc(doc(db, "rooms", "room-react-1", "participants", "user-1"), {userId: "user-1", role: "audience"});
      await setDoc(doc(db, "rooms", "room-react-1", "messages", "msg-1"), {
        senderId: "host-1", roomId: "room-react-1", content: "hello",
      });
    });

    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    // Participant can add own reaction (reactionId == uid)
    const reactionRef = doc(selfDb, "rooms", "room-react-1", "messages", "msg-1", "reactions", "user-1");
    await assertSucceeds(setDoc(reactionRef, {
      userId: "user-1", emoji: "👏", timestamp: serverTimestamp(),
    }));

    // Non-participant or spoofed reactionId is rejected
    await assertFails(setDoc(doc(otherDb, "rooms", "room-react-1", "messages", "msg-1", "reactions", "user-1"), {
      userId: "user-2", emoji: "👎", timestamp: serverTimestamp(),
    }));

    // Self can delete own reaction
    await assertSucceeds(deleteDoc(reactionRef));
  });

  it("enforces user bookmarks self-only create and delete", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "users", "user-1", "bookmarks", "bm-1"), {
      postId: "post-abc", savedAt: serverTimestamp(),
    }));

    await assertFails(setDoc(doc(otherDb, "users", "user-1", "bookmarks", "bm-bad"), {
      postId: "post-xyz", savedAt: serverTimestamp(),
    }));

    await assertSucceeds(deleteDoc(doc(selfDb, "users", "user-1", "bookmarks", "bm-1")));
  });

  it("enforces user privacy self-only write", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "users", "user-1", "privacy", "settings"), {
      isPrivate: false, updatedAt: serverTimestamp(),
    }, {merge: true}));

    await assertFails(setDoc(doc(otherDb, "users", "user-1", "privacy", "settings"), {
      isPrivate: true,
    }, {merge: true}));
  });

  it("allows discovery owners and recipients without exposing other swipes", async () => {
    const ownerDb = testEnv.authenticatedContext("user-1").firestore();
    const recipientDb = testEnv.authenticatedContext("user-2").firestore();
    const outsiderDb = testEnv.authenticatedContext("user-3").firestore();
    const swipeRef = doc(ownerDb, "users", "user-1", "discovery", "user-2");

    await assertSucceeds(setDoc(swipeRef, {
      candidateId: "user-2",
      isLike: true,
      createdAt: serverTimestamp(),
    }));
    await assertFails(setDoc(
      doc(recipientDb, "users", "user-1", "discovery", "user-3"),
      {
        candidateId: "user-3",
        isLike: true,
        createdAt: serverTimestamp(),
      },
    ));

    await assertSucceeds(getDoc(doc(
      recipientDb,
      "users",
      "user-1",
      "discovery",
      "user-2",
    )));
    await assertFails(getDoc(doc(
      outsiderDb,
      "users",
      "user-1",
      "discovery",
      "user-2",
    )));
    await assertSucceeds(getDocs(query(
      collectionGroup(recipientDb, "discovery"),
      where("candidateId", "==", "user-2"),
      where("isLike", "==", true),
    )));
  });

  it("allows profile viewers to record views and owners to read them", async () => {
    const ownerDb = testEnv.authenticatedContext("user-1").firestore();
    const viewerDb = testEnv.authenticatedContext("user-2").firestore();
    const outsiderDb = testEnv.authenticatedContext("user-3").firestore();
    const viewRef = doc(
      viewerDb,
      "users",
      "user-1",
      "profileViews",
      "view-1",
    );

    await assertSucceeds(setDoc(viewRef, {
      viewerId: "user-2",
      viewedUserId: "user-1",
      createdAt: serverTimestamp(),
    }));
    await assertFails(setDoc(
      doc(viewerDb, "users", "user-1", "profileViews", "view-spoofed"),
      {
        viewerId: "user-3",
        viewedUserId: "user-1",
        createdAt: serverTimestamp(),
      },
    ));
    await assertSucceeds(getDoc(doc(
      ownerDb,
      "users",
      "user-1",
      "profileViews",
      "view-1",
    )));
    await assertFails(getDoc(doc(
      outsiderDb,
      "users",
      "user-1",
      "profileViews",
      "view-1",
    )));
  });

  it("enforces activity_feed self-userId create", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "activity_feed", "af-1"), {
      userId: "user-1", type: "joined_room", targetId: "room-1",
      createdAt: serverTimestamp(), metadata: {},
    }));

    // Cannot create activity with someone else's userId
    await assertFails(setDoc(doc(otherDb, "activity_feed", "af-bad"), {
      userId: "user-1", type: "joined_room", targetId: "room-1",
      createdAt: serverTimestamp(), metadata: {},
    }));
  });

  it("enforces groups creator-only create and member join/leave", async () => {
    const creatorDb = testEnv.authenticatedContext("creator-1").firestore();
    const memberDb = testEnv.authenticatedContext("member-1").firestore();

    // Creator creates group with self in members
    await assertSucceeds(setDoc(doc(creatorDb, "groups", "grp-1"), {
      name: "Test Group", description: "desc",
      creatorId: "creator-1", adminId: "creator-1",
      memberIds: ["creator-1"], memberCount: 1,
      createdAt: serverTimestamp(),
    }));

    // Cannot spoof creatorId
    await assertFails(setDoc(doc(memberDb, "groups", "grp-bad"), {
      name: "Hacked", description: "hack",
      creatorId: "creator-1", adminId: "member-1",
      memberIds: ["member-1"], memberCount: 1,
      createdAt: serverTimestamp(),
    }));

    // Member can join (only memberIds/memberCount change)
    await assertSucceeds(updateDoc(doc(memberDb, "groups", "grp-1"), {
      memberIds: ["creator-1", "member-1"], memberCount: 2,
    }));
  });

  it("enforces group posts author identity", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "groups", "grp-post-1"), {
        creatorId: "creator-1", adminId: "creator-1",
        memberIds: ["creator-1", "author-1"], memberCount: 2,
      });
    });

    const authorDb = testEnv.authenticatedContext("author-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-99").firestore();

    await assertSucceeds(setDoc(doc(authorDb, "groups", "grp-post-1", "posts", "post-1"), {
      groupId: "grp-post-1", authorId: "author-1", authorName: "Author",
      authorAvatarUrl: null, content: "hello group",
      tags: [], createdAt: serverTimestamp(), likeCount: 0, likedBy: [],
    }));

    // Cannot forge authorId
    await assertFails(setDoc(doc(otherDb, "groups", "grp-post-1", "posts", "post-bad"), {
      groupId: "grp-post-1", authorId: "author-1", authorName: "Hacker",
      authorAvatarUrl: null, content: "injected",
      tags: [], createdAt: serverTimestamp(), likeCount: 0, likedBy: [],
    }));
  });

  it("enforces userCamPermissions self-only write", async () => {
    const selfDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-2").firestore();

    await assertSucceeds(setDoc(doc(selfDb, "userCamPermissions", "user-1"), {
      allowedViewers: ["user-2"], updatedAt: serverTimestamp(),
    }, {merge: true}));

    // Cannot write to another user's cam permissions
    await assertFails(setDoc(doc(otherDb, "userCamPermissions", "user-1"), {
      allowedViewers: [], updatedAt: serverTimestamp(),
    }, {merge: true}));
  });

  it("enforces posts like update allows only likes and likeCount fields", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "posts", "post-like-1"), {
        authorId: "author-1", content: "test post", likes: [], likeCount: 0,
      });
    });

    const userDb = testEnv.authenticatedContext("user-1").firestore();

    // Signed-in user can update only likes/likeCount
    await assertSucceeds(updateDoc(doc(userDb, "posts", "post-like-1"), {
      likes: ["user-1"], likeCount: 1,
    }));

    // Cannot update other fields (e.g. content)
    await assertFails(updateDoc(doc(userDb, "posts", "post-like-1"), {
      content: "hacked content",
    }));
  });

  it("enforces friendships update requires existing actor ownership", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      // friendship between user-A and user-B — user-3 is a stranger
      await setDoc(doc(db, "friendships", "fs-stranger-1"), {
        userA: "user-A", userB: "user-B", users: ["user-A", "user-B"],
      });
    });

    const strangerDb = testEnv.authenticatedContext("user-3").firestore();
    const participantDb = testEnv.authenticatedContext("user-A").firestore();

    // Stranger cannot update even if they set userA in payload
    await assertFails(updateDoc(doc(strangerDb, "friendships", "fs-stranger-1"), {
      userA: "user-3", userB: "user-B",
    }));

    // Participant (existing userA) can update
    await assertSucceeds(updateDoc(doc(participantDb, "friendships", "fs-stranger-1"), {
      userA: "user-A", userB: "user-B", status: "accepted",
    }));
  });

  it("enforces friend_links update requires existing actor ownership", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "friend_links", "fl-stranger-1"), {
        users: ["user-A", "user-B"], status: "pending",
      });
    });

    const strangerDb = testEnv.authenticatedContext("user-3").firestore();
    const participantDb = testEnv.authenticatedContext("user-A").firestore();

    // Stranger cannot update
    await assertFails(updateDoc(doc(strangerDb, "friend_links", "fl-stranger-1"), {
      users: ["user-3", "user-B"], status: "accepted",
    }));

    // Participant can update
    await assertSucceeds(updateDoc(doc(participantDb, "friend_links", "fl-stranger-1"), {
      users: ["user-A", "user-B"], status: "accepted",
    }));
  });

  it("allows only the room host to force mute and the participant to consent to unmute", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-host-mute"), {
        hostId: "host-1",
        ownerId: "host-1",
        isAdult: false,
      });
      await setDoc(doc(db, "rooms", "room-host-mute", "participants", "user-1"), {
        userId: "user-1",
        role: "audience",
        isMuted: false,
      });
    });

    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const participantDb = testEnv.authenticatedContext("user-1").firestore();
    const strangerDb = testEnv.authenticatedContext("user-2").firestore();
    const participantPath = ["rooms", "room-host-mute", "participants", "user-1"];

    await assertFails(updateDoc(doc(participantDb, ...participantPath), {
      isMuted: true,
      mutedBy: "user-1",
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(strangerDb, ...participantPath), {
      isMuted: true,
      mutedBy: "user-2",
      updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(updateDoc(doc(hostDb, ...participantPath), {
      isMuted: true,
      mutedBy: "host-1",
      updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(updateDoc(doc(participantDb, ...participantPath), {
      isMuted: false,
      mutedBy: deleteField(),
      updatedAt: serverTimestamp(),
    }));
  });

  it("allows production room creation but rejects client-created test rooms", async () => {
    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const roomData = {
      name: "Production room",
      meta: {title: "Production room"},
      hostId: "host-1",
      ownerId: "host-1",
      isLive: true,
      isAdult: false,
      isTestRoom: false,
      subscriberOnly: false,
      audienceUserIds: ["host-1"],
      stageUserIds: [],
      memberCount: 1,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    };

    await assertSucceeds(
      setDoc(doc(hostDb, "rooms", "production-room"), roomData),
    );
    await assertFails(
      setDoc(doc(hostDb, "rooms", "hidden-test-room"), {
        ...roomData,
        isTestRoom: true,
      }),
    );
  });

  it("limits room population updates to the caller's own audience lifecycle", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-population"), {
        name: "Population room",
        hostId: "host-1",
        ownerId: "host-1",
        isLive: true,
        isAdult: false,
        isLocked: false,
        audienceUserIds: ["listener-1"],
        stageUserIds: ["speaker-1"],
        participantAvatarUrlsById: {
          "listener-1": "listener.png",
          "speaker-1": "speaker.png",
        },
        memberCount: 2,
        spotlightUserId: "speaker-1",
      });
      await setDoc(
        doc(db, "rooms", "room-population", "participants", "listener-1"),
        {userId: "listener-1", role: "audience"},
      );
    });

    const attackerDb = testEnv.authenticatedContext("attacker-1").firestore();
    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    const roomRef = doc(attackerDb, "rooms", "room-population");

    await assertFails(updateDoc(roomRef, {
      stageUserIds: ["speaker-1", "attacker-1"],
      memberCount: 3,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(roomRef, {
      audienceUserIds: [],
      memberCount: 1,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(roomRef, {memberCount: 999}));
    await assertFails(updateDoc(roomRef, {spotlightUserId: "attacker-1"}));
    await assertFails(updateDoc(roomRef, {
      audienceUserAvatarUrls: ["attacker.png"],
    }));
    await assertFails(updateDoc(roomRef, {
      participantAvatarUrlsById: {
        "listener-1": "attacker.png",
        "speaker-1": "speaker.png",
      },
    }));
    await assertFails(updateDoc(roomRef, {
      audienceUserIds: ["listener-1", "attacker-1"],
      memberCount: 3,
      updatedAt: serverTimestamp(),
    }));

    await assertSucceeds(runTransaction(attackerDb, async (transaction) => {
      transaction.set(
        doc(
          attackerDb,
          "rooms",
          "room-population",
          "participants",
          "attacker-1",
        ),
        {
          userId: "attacker-1",
          role: "audience",
          isMuted: false,
          isBanned: false,
          joinedAt: serverTimestamp(),
          lastActiveAt: serverTimestamp(),
        },
      );
      transaction.update(roomRef, {
        audienceUserIds: ["listener-1", "attacker-1"],
        audienceUserAvatarUrls: [],
        stageUserIds: ["speaker-1"],
        stageUserAvatarUrls: [],
        participantAvatarUrlsById: {
          "listener-1": "listener.png",
          "speaker-1": "speaker.png",
          "attacker-1": "attacker.png",
        },
        memberCount: 3,
        updatedAt: serverTimestamp(),
      });
    }));

    await assertSucceeds(runTransaction(attackerDb, async (transaction) => {
      transaction.update(roomRef, {
        audienceUserIds: ["listener-1"],
        stageUserIds: ["speaker-1"],
        participantAvatarUrlsById: {
          "listener-1": "listener.png",
          "speaker-1": "speaker.png",
        },
        memberCount: 2,
        updatedAt: serverTimestamp(),
      });
      transaction.delete(
        doc(
          attackerDb,
          "rooms",
          "room-population",
          "participants",
          "attacker-1",
        ),
      );
    }));

    await assertSucceeds(updateDoc(
      doc(hostDb, "rooms", "room-population"),
      {
        audienceUserIds: ["listener-1", "speaker-1"],
        stageUserIds: [],
        memberCount: 2,
        spotlightUserId: null,
        updatedAt: serverTimestamp(),
      },
    ));
  });

  it("prevents participant and member role self-promotion", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-roles"), {
        hostId: "host-1",
        ownerId: "host-1",
        isAdult: false,
        isLocked: false,
      });
      for (const queueName of ["mic_access_requests", "micQueue"]) {
        await setDoc(doc(db, "rooms", "room-roles", queueName, "request-1"), {
          id: "request-1",
          roomId: "room-roles",
          requesterId: "listener-1",
          hostId: "host-1",
          status: "pending",
          priority: 1,
          expiresAt: Timestamp.fromDate(new Date(Date.now() + 60000)),
          createdAt: Timestamp.now(),
          updatedAt: Timestamp.now(),
        });
      }
    });

    const audienceDb = testEnv.authenticatedContext("audience-1").firestore();
    await assertSucceeds(setDoc(
      doc(audienceDb, "rooms", "room-roles", "participants", "audience-1"),
      {
        userId: "audience-1",
        role: "audience",
        isMuted: false,
        isBanned: false,
        joinedAt: serverTimestamp(),
        lastActiveAt: serverTimestamp(),
      },
    ));

    for (const role of ["moderator", "cohost", "host", "admin", "speaker"]) {
      const userId = `self-${role}`;
      const db = testEnv.authenticatedContext(userId).firestore();
      await assertFails(setDoc(
        doc(db, "rooms", "room-roles", "participants", userId),
        {userId, role, joinedAt: serverTimestamp()},
      ));
    }

    const hostDb = testEnv.authenticatedContext("host-1").firestore();
    await assertSucceeds(setDoc(
      doc(hostDb, "rooms", "room-roles", "participants", "host-1"),
      {
        userId: "host-1",
        role: "host",
        isMuted: false,
        isBanned: false,
        joinedAt: serverTimestamp(),
        lastActiveAt: serverTimestamp(),
      },
    ));

    const attackerDb = testEnv.authenticatedContext("attacker-1").firestore();
    await assertFails(setDoc(
      doc(attackerDb, "rooms", "room-roles", "participants", "attacker-1"),
      {
        userId: "attacker-1",
        role: "audience",
        rankTier: 999,
        joinedAt: serverTimestamp(),
      },
    ));
    await assertFails(setDoc(
      doc(attackerDb, "rooms", "room-roles", "participants", "victim-1"),
      {userId: "victim-1", role: "audience"},
    ));
    await assertFails(setDoc(
      doc(attackerDb, "rooms", "room-roles", "members", "attacker-1"),
      {
        userId: "attacker-1",
        role: "owner",
        joinedAt: serverTimestamp(),
        lastActiveAt: serverTimestamp(),
      },
    ));

    for (const queueName of ["mic_access_requests", "micQueue"]) {
      await assertFails(updateDoc(
        doc(audienceDb, "rooms", "room-roles", queueName, "request-1"),
        {status: "approved", updatedAt: serverTimestamp()},
      ));
    }
  });

  it("blocks anonymous sensitive room reads and protects gift events", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "rooms", "room-private-data"), {
        hostId: "host-1",
        ownerId: "host-1",
        isAdult: false,
        allowGuestAccess: true,
      });
      await setDoc(
        doc(db, "rooms", "room-private-data", "participants", "user-1"),
        {userId: "user-1", role: "audience"},
      );
      await setDoc(
        doc(db, "rooms", "room-private-data", "presence", "user-1"),
        {online: true},
      );
      await setDoc(
        doc(db, "rooms", "room-private-data", "mod_log", "entry-1"),
        {action: "mute"},
      );
      await setDoc(
        doc(db, "rooms", "room-private-data", "policies", "settings"),
        {allowChat: true},
      );
      await setDoc(
        doc(db, "rooms", "room-private-data", "slots", "slot-1"),
        {userId: "user-1"},
      );
      await setDoc(
        doc(db, "rooms", "room-private-data", "photos", "photo-1"),
        {url: "https://example.invalid/photo.png"},
      );
      await setDoc(
        doc(db, "rooms", "room-private-data", "gift_events", "gift-1"),
        {senderId: "user-1", receiverId: "user-2", coinValue: 100},
      );
    });

    const anonDb = testEnv.unauthenticatedContext().firestore();
    for (const [collectionName, docId] of [
      ["presence", "user-1"],
      ["mod_log", "entry-1"],
      ["policies", "settings"],
      ["slots", "slot-1"],
      ["photos", "photo-1"],
      ["gift_events", "gift-1"],
    ]) {
      await assertFails(getDoc(
        doc(anonDb, "rooms", "room-private-data", collectionName, docId),
      ));
    }
    await assertFails(getDocs(
      collection(anonDb, "rooms", "room-private-data", "presence"),
    ));
    await assertFails(getDocs(
      collection(anonDb, "rooms", "room-private-data", "mod_log"),
    ));

    const participantDb = testEnv.authenticatedContext("user-1").firestore();
    const outsiderDb = testEnv.authenticatedContext("outsider-1").firestore();
    const giftRef = doc(
      participantDb,
      "rooms",
      "room-private-data",
      "gift_events",
      "gift-1",
    );
    await assertSucceeds(getDoc(giftRef));
    await assertFails(getDoc(doc(
      outsiderDb,
      "rooms",
      "room-private-data",
      "gift_events",
      "gift-1",
    )));
    await assertFails(setDoc(
      doc(
        participantDb,
        "rooms",
        "room-private-data",
        "gift_events",
        "gift-forged",
      ),
      {senderId: "user-1", receiverId: "user-2", coinValue: 100},
    ));
    await assertFails(updateDoc(giftRef, {coinValue: 1000}));
    await assertFails(deleteDoc(giftRef));
  });

  it("keeps privilege, wallet, admin, and transaction state server-authoritative", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "wallets", "user-1"), {
        coinBalance: 100,
        cashBalance: 10,
      });
      await setDoc(doc(db, "users", "user-1", "wallet", "primary"), {
        coinBalance: 100,
      });
      await setDoc(doc(db, "transactions", "tx-locked"), {
        participants: ["user-1", "user-2"],
        senderId: "user-1",
        receiverId: "user-2",
        amount: 10,
        status: "succeeded",
      });
      await setDoc(doc(db, "roles", "admins", "members", "user-1"), {
        grantedAt: Timestamp.now(),
      });
    });

    const restrictedFields = [
      "admin",
      "isAdmin",
      "role",
      "roles",
      "coins",
      "coinBalance",
      "cashBalance",
      "wallet",
    ];
    for (const field of restrictedFields) {
      const userId = `new-${field.toLowerCase()}`;
      const db = testEnv.authenticatedContext(userId).firestore();
      await assertFails(setDoc(doc(db, "users", userId), {
        uid: userId,
        username: userId,
        createdAt: serverTimestamp(),
        [field]: field === "roles" ? ["admin"] : true,
      }));
    }

    const ownerDb = testEnv.authenticatedContext("user-1").firestore();
    const otherDb = testEnv.authenticatedContext("user-3").firestore();
    for (const field of restrictedFields) {
      await assertFails(updateDoc(doc(ownerDb, "users", "user-1"), {
        [field]: field === "roles" ? ["admin"] : true,
      }));
    }

    await assertSucceeds(getDoc(doc(ownerDb, "wallets", "user-1")));
    await assertFails(getDoc(doc(otherDb, "wallets", "user-1")));
    await assertFails(updateDoc(doc(ownerDb, "wallets", "user-1"), {
      coinBalance: 1000,
    }));
    await assertFails(deleteDoc(doc(ownerDb, "wallets", "user-1")));
    await assertFails(setDoc(doc(ownerDb, "wallets", "forged"), {
      coinBalance: 1000,
    }));
    await assertSucceeds(getDoc(
      doc(ownerDb, "users", "user-1", "wallet", "primary"),
    ));
    await assertFails(getDoc(
      doc(otherDb, "users", "user-1", "wallet", "primary"),
    ));
    await assertFails(updateDoc(
      doc(ownerDb, "users", "user-1", "wallet", "primary"),
      {coinBalance: 1000},
    ));
    await assertFails(deleteDoc(
      doc(ownerDb, "users", "user-1", "wallet", "primary"),
    ));

    for (const userId of ["user-1", "user-2", "user-3"]) {
      const db = testEnv.authenticatedContext(userId).firestore();
      await assertFails(updateDoc(doc(db, "transactions", "tx-locked"), {
        amount: 1000,
      }));
      await assertFails(deleteDoc(doc(db, "transactions", "tx-locked")));
    }

    await assertFails(setDoc(
      doc(ownerDb, "roles", "admins", "members", "attacker"),
      {
        grantedAt: serverTimestamp(),
      },
    ));
    await assertFails(updateDoc(
      doc(ownerDb, "roles", "admins", "members", "user-1"),
      {
        grantedAt: serverTimestamp(),
      },
    ));
    await assertFails(deleteDoc(
      doc(ownerDb, "roles", "admins", "members", "user-1"),
    ));
  });

  it("scopes wallet ledger and referral reads while keeping writes server-only", async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "wallet_ledger", "ledger-1"), {
        userId: "user-1",
        amount: 10,
        type: "daily_checkin_reward",
      });
      await setDoc(doc(db, "referral_codes", "MIXVY123"), {
        ownerUserId: "user-1",
        isActive: true,
      });
      await setDoc(doc(db, "referrals", "user-2"), {
        referrerUserId: "user-1",
        referredUserId: "user-2",
        participantIds: ["user-1", "user-2"],
      });
      await setDoc(doc(db, "referral_earnings", "earning-1"), {
        beneficiaryUserId: "user-1",
        amount: 5,
      });
    });

    const ownerDb = testEnv.authenticatedContext("user-1").firestore();
    const referredDb = testEnv.authenticatedContext("user-2").firestore();
    const outsiderDb = testEnv.authenticatedContext("outsider").firestore();

    await assertSucceeds(getDoc(doc(ownerDb, "wallet_ledger", "ledger-1")));
    await assertFails(getDoc(doc(outsiderDb, "wallet_ledger", "ledger-1")));
    await assertSucceeds(getDocs(query(
      collection(ownerDb, "referral_codes"),
      where("ownerUserId", "==", "user-1"),
    )));
    await assertFails(getDoc(doc(outsiderDb, "referral_codes", "MIXVY123")));
    await assertSucceeds(getDocs(query(
      collection(ownerDb, "referrals"),
      where("referrerUserId", "==", "user-1"),
    )));
    await assertSucceeds(getDoc(doc(referredDb, "referrals", "user-2")));
    await assertFails(getDoc(doc(outsiderDb, "referrals", "user-2")));
    await assertSucceeds(getDocs(query(
      collection(ownerDb, "referral_earnings"),
      where("beneficiaryUserId", "==", "user-1"),
    )));
    await assertFails(getDoc(
      doc(outsiderDb, "referral_earnings", "earning-1"),
    ));

    const serverOnlyDocs = [
      ["wallet_ledger", "forged-ledger", {userId: "user-1", amount: 1000}],
      ["referral_codes", "FORGED", {ownerUserId: "user-1"}],
      ["referrals", "forged-referral", {
        referrerUserId: "user-1",
        referredUserId: "user-2",
      }],
      ["referral_earnings", "forged-earning", {
        beneficiaryUserId: "user-1",
        amount: 1000,
      }],
    ];
    for (const [collectionName, documentId, data] of serverOnlyDocs) {
      await assertFails(setDoc(
        doc(ownerDb, collectionName, documentId),
        data,
      ));
    }
  });
});
