"use strict";

function isNonEmptyString(value) {
  return typeof value === "string" && value.trim().length > 0;
}

function uniqueStringList(value) {
  if (!Array.isArray(value)) return [];
  return [...new Set(
    value
      .filter(isNonEmptyString)
      .map((item) => item.trim()),
  )];
}

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function normalizeRoomPopulation(data, participantDocs = []) {
  const stageUserIds = uniqueStringList(data.stageUserIds);
  const stageSet = new Set(stageUserIds);
  const audienceUserIds = uniqueStringList(data.audienceUserIds)
    .filter((userId) => !stageSet.has(userId));
  const activeUserIds = new Set([...stageUserIds, ...audienceUserIds]);
  const participantAvatarUrlsById = {};

  if (isRecord(data.participantAvatarUrlsById)) {
    for (const [rawUserId, rawUrl] of Object.entries(
      data.participantAvatarUrlsById,
    )) {
      const userId = rawUserId.trim();
      const url = typeof rawUrl === "string" ? rawUrl.trim() : "";
      if (userId && url && activeUserIds.has(userId)) {
        participantAvatarUrlsById[userId] = url;
      }
    }
  }

  for (const participantDoc of participantDocs) {
    const participant = participantDoc.data() || {};
    const userId = isNonEmptyString(participant.userId)
      ? participant.userId.trim()
      : participantDoc.id.trim();
    const photoUrl = isNonEmptyString(participant.photoUrl)
      ? participant.photoUrl.trim()
      : "";
    if (activeUserIds.has(userId) && photoUrl) {
      participantAvatarUrlsById[userId] = photoUrl;
    }
  }

  return {
    stageUserIds,
    audienceUserIds,
    participantAvatarUrlsById,
    memberCount: stageUserIds.length + audienceUserIds.length,
  };
}

function getRoomPopulationViolations(data) {
  const violations = [];
  const stageUserIds = uniqueStringList(data.stageUserIds);
  const audienceUserIds = uniqueStringList(data.audienceUserIds);
  const stageSet = new Set(stageUserIds);
  const audienceSet = new Set(audienceUserIds);

  if (!Array.isArray(data.stageUserIds)) {
    violations.push({
      rule: "stageUserIds_not_array",
      details: `got: ${typeof data.stageUserIds}`,
    });
  } else if (stageUserIds.length !== data.stageUserIds.length) {
    violations.push({
      rule: "stageUserIds_not_unique_non_empty_strings",
      details: `count=${data.stageUserIds.length} normalized=${stageUserIds.length}`,
    });
  }

  if (!Array.isArray(data.audienceUserIds)) {
    violations.push({
      rule: "audienceUserIds_not_array",
      details: `got: ${typeof data.audienceUserIds}`,
    });
  } else if (audienceUserIds.length !== data.audienceUserIds.length) {
    violations.push({
      rule: "audienceUserIds_not_unique_non_empty_strings",
      details: `count=${data.audienceUserIds.length} normalized=${audienceUserIds.length}`,
    });
  }

  const overlap = stageUserIds.filter((userId) => audienceSet.has(userId));
  if (overlap.length > 0) {
    violations.push({
      rule: "stage_audience_overlap",
      details: `userIds=${JSON.stringify(overlap)}`,
    });
  }

  const expectedMemberCount = stageSet.size + audienceSet.size - overlap.length;
  if (!Number.isInteger(data.memberCount) ||
      data.memberCount !== expectedMemberCount) {
    violations.push({
      rule: "memberCount_mismatch",
      details: `got=${JSON.stringify(data.memberCount)} expected=${expectedMemberCount}`,
    });
  }

  if (!isRecord(data.participantAvatarUrlsById)) {
    violations.push({
      rule: "participantAvatarUrlsById_not_map",
      details: `got: ${typeof data.participantAvatarUrlsById}`,
    });
  } else {
    const activeUserIds = new Set([...stageSet, ...audienceSet]);
    for (const [userId, url] of Object.entries(
      data.participantAvatarUrlsById,
    )) {
      if (!activeUserIds.has(userId)) {
        violations.push({
          rule: "avatar_map_contains_inactive_user",
          details: `userId=${JSON.stringify(userId)}`,
        });
      } else if (!isNonEmptyString(url)) {
        violations.push({
          rule: "avatar_map_contains_invalid_url",
          details: `userId=${JSON.stringify(userId)}`,
        });
      }
    }
  }

  const legacyStageAvatars = data.stageUserAvatarUrls;
  const legacyAudienceAvatars = data.audienceUserAvatarUrls;
  const hasInvalidLegacyAvatars =
    ("stageUserAvatarUrls" in data &&
      (!Array.isArray(legacyStageAvatars) ||
        legacyStageAvatars.length > 0)) ||
    ("audienceUserAvatarUrls" in data &&
      (!Array.isArray(legacyAudienceAvatars) ||
        legacyAudienceAvatars.length > 0));
  if (hasInvalidLegacyAvatars) {
    violations.push({
      rule: "legacy_positional_avatar_arrays_not_empty",
      details: "legacy avatar arrays must be absent or empty",
    });
  }

  return violations;
}

module.exports = {
  getRoomPopulationViolations,
  normalizeRoomPopulation,
};
