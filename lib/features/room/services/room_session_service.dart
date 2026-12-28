import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firestore/firestore_debug_tracing.dart';
import '../../../core/telemetry/app_telemetry.dart';
import '../../../services/moderation_service.dart';
import '../../../services/presence_controller.dart';
import '../../../services/room_session_gateway.dart';
import '../providers/room_firestore_provider.dart';

class RoomJoinResult {
  const RoomJoinResult._({
    required this.isSuccess,
    this.errormessage,
    this.joinedAt,
    this.excludedUserIds = const <String>{},
  });

  const RoomJoinResult.success({
    required DateTime joinedAt,
    Set<String> excludedUserIds = const <String>{},
  }) : this._(
          isSuccess: true,
          joinedAt: joinedAt,
          excludedUserIds: excludedUserIds,
        );

  const RoomJoinResult.failure(
    String errormessage, {
    Set<String> excludedUserIds = const <String>{},
  }) : this._(
          isSuccess: false,
          errormessage: errormessage,
          excludedUserIds: excludedUserIds,
        );

  final bool isSuccess;
  final String? errormessage;
  final DateTime? joinedAt;
  final Set<String> excludedUserIds;
}

final roomSessionServiceProvider = Provider<RoomSessionService>((ref) {
  return RoomSessionService(
    firestore: ref.watch(roomFirestoreProvider),
    roomSessionGateway: RoomSessionGateway(ref.watch(roomFirestoreProvider)),
    presenceController: ref.read(presenceControllerProvider.notifier),
  );
});

class RoomSessionService {
  RoomSessionService({
    required FirebaseFirestore firestore,
    required RoomSessionGateway roomSessionGateway,
    required PresenceController presenceController,
  })  : _firestore = firestore,
        _roomSessionGateway = roomSessionGateway,
        _presenceController = presenceController;

  // Keep sync interval below the controller heartbeat period (20s) so each
  // heartbeat can refresh lastActiveAt instead of being throttled out.
  static const Duration participantSyncInterval = Duration(seconds: 15);

  final FirebaseFirestore _firestore;
  final RoomSessionGateway _roomSessionGateway;
  final PresenceController _presenceController;

  String _asString(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        return trimmed;
      }
    }
    return fallback;
  }

  bool _asBool(dynamic value, {bool fallback = false}) {
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0;
    }
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
        return true;
      }
      if (normalized == 'false' || normalized == '0' || normalized == 'no') {
        return false;
      }
    }
    return fallback;
  }

  Map<String, String> _asStringMap(dynamic value) {
    if (value is! Map) {
      return <String, String>{};
    }

    return {
      for (final entry in value.entries)
        if (entry.key is String &&
            entry.value is String &&
            (entry.key as String).trim().isNotEmpty &&
            (entry.value as String).trim().isNotEmpty)
          (entry.key as String).trim(): (entry.value as String).trim(),
    };
  }

  bool _hasCompleteProfileData(Map<String, dynamic> data) {
    final username = _asString(data['username']);
    final age = (data['age'] as num?)?.toInt() ?? 0;
    final location = _asString(data['location']);
    final relationshipStatus = _asString(data['relationshipStatus']);
    final avatarUrl =
        _asString(data['avatarUrl'], fallback: _asString(data['photoUrl']));
    final coverPhotoUrl = _asString(data['coverPhotoUrl']);
    final galleryUrls = data['galleryUrls'];
    return username.isNotEmpty &&
        age >= 18 &&
        location.isNotEmpty &&
        relationshipStatus.isNotEmpty &&
        avatarUrl.isNotEmpty &&
        coverPhotoUrl.isNotEmpty &&
        galleryUrls is List &&
        galleryUrls.isNotEmpty;
  }

  String _participantRoleFromMemberRole(String memberRole) {
    switch (memberRole.trim().toLowerCase()) {
      case 'owner':
      case 'host':
        return 'host';
      case 'cohost':
      case 'moderator':
      case 'trusted_speaker':
      case 'stage':
        return memberRole.trim().toLowerCase();
      default:
        return 'audience';
    }
  }

  Future<RoomJoinResult> joinRoom({
    required String roomId,
    required String userId,
    String? displayName,
    String? photoUrl,
    bool isTestAccount = false,
    Transaction? transaction,
  }) async {
    final normalizedRoomId = roomId.trim();
    final normalizedUserId = userId.trim();
    final normalizedDisplayName = displayName?.trim() ?? '';
    final normalizedPhotoUrl = photoUrl?.trim() ?? '';
    if (normalizedRoomId.isEmpty || normalizedUserId.isEmpty) {
      return const RoomJoinResult.failure(
        'Could not join room. Please try again.',
      );
    }

    AppTelemetry.updateRoomState(
      roomId: normalizedRoomId,
      joinedUserId: normalizedUserId,
      roomPhase: 'joining',
      roomError: null,
    );
    AppTelemetry.logAction(
      domain: 'room',
      action: 'join',
      message: 'Attempting room join.',
      roomId: normalizedRoomId,
      userId: normalizedUserId,
      result: 'start',
    );

    final now = DateTime.now();
    final roomDoc = await traceFirestoreRead(
      path: 'rooms/$normalizedRoomId',
      operation: 'get_room_for_join',
      roomId: normalizedRoomId,
      userId: normalizedUserId,
      action: () => _roomSessionGateway.getRoom(normalizedRoomId),
    );
    if (!roomDoc.exists) {
      AppTelemetry.updateRoomState(
        roomId: normalizedRoomId,
        joinedUserId: null,
        roomPhase: 'error',
        roomError: 'This room no longer exists.',
      );
      return const RoomJoinResult.failure('This room no longer exists.');
    }

    // Validate room is readable by the user
    final isRoomAdult = _asBool(roomDoc.data()?['isAdult']);
    if (isRoomAdult) {
      // Adult room: check if user is verified
      final verificationDoc = await traceFirestoreRead(
        path: 'verification/$normalizedUserId',
        operation: 'get_verification_for_adult_room_join',
        roomId: normalizedRoomId,
        userId: normalizedUserId,
        action: () => _roomSessionGateway.getVerification(normalizedUserId),
      );

      final isAdultVerified = verificationDoc.exists &&
          _asBool(verificationDoc.data()?['isAdultVerified'],
              fallback: false) &&
          verificationDoc.data()?['verificationStatus'] == 'verified';

      if (!isAdultVerified) {
        AppTelemetry.logAction(
          domain: 'room',
          action: 'join_adult_room_verification_failed',
          message: 'User not verified as adult',
          roomId: normalizedRoomId,
          userId: normalizedUserId,
          result: 'blocked',
        );
        AppTelemetry.updateRoomState(
          roomId: normalizedRoomId,
          joinedUserId: null,
          roomPhase: 'error',
          roomError:
              'This room is for verified adults only. Please complete adult verification.',
        );
        return const RoomJoinResult.failure(
          'This room is for verified adults only. Please complete adult verification.',
        );
      }
    }

    // Check if user's profile is complete
    final userDoc = await traceFirestoreRead(
      path: 'users/$normalizedUserId',
      operation: 'get_user_profile_for_join',
      roomId: normalizedRoomId,
      userId: normalizedUserId,
      action: () => _roomSessionGateway.getUser(normalizedUserId),
    );

    if (!userDoc.exists) {
      // Do not block room entry when profile bootstrap is delayed.
      AppTelemetry.logAction(
        domain: 'room',
        action: 'join_profile_missing_non_blocking',
        message:
            'Profile document missing; continuing join with fallback identity.',
        roomId: normalizedRoomId,
        userId: normalizedUserId,
        result: 'warn',
      );
    }

    final userData = userDoc.data() ?? const <String, dynamic>{};
    final isProfileComplete =
        _asBool(userData['isComplete'], fallback: false) ||
            _hasCompleteProfileData(userData);

    if (!isProfileComplete) {
      AppTelemetry.logAction(
        domain: 'room',
        action: 'join_profile_incomplete_non_blocking',
        message: 'Profile is incomplete; continuing join.',
        roomId: normalizedRoomId,
        userId: normalizedUserId,
        result: 'warn',
      );
    }

    final ownerId = _asString(
      roomDoc.data()?['ownerId'],
      fallback: _asString(roomDoc.data()?['hostId']),
    );
    final moderationService = ModerationService(firestore: _firestore);
    final excludedUserIds = await moderationService.getExcludedUserIds(
      normalizedUserId,
    );

    if (ownerId.isNotEmpty) {
      final hasBlockingRelationship = await moderationService
          .hasBlockingRelationship(normalizedUserId, ownerId);
      if (hasBlockingRelationship) {
        return RoomJoinResult.failure(
          'You cannot join this room.',
          excludedUserIds: excludedUserIds,
        );
      }
    }

    if (excludedUserIds.isNotEmpty) {
      final participantsSnapshot = await traceFirestoreRead(
        path: 'rooms/$normalizedRoomId/participants',
        operation: 'get_room_participants_for_join',
        roomId: normalizedRoomId,
        userId: normalizedUserId,
        action: () => _roomSessionGateway.getParticipants(normalizedRoomId),
      );
      final hasBlockedParticipant = participantsSnapshot.docs.any((doc) {
        final participantData = doc.data();
        final participantId = _asString(
          participantData['userId'],
          fallback: doc.id,
        );
        return participantId.isNotEmpty &&
            participantId != normalizedUserId &&
            excludedUserIds.contains(participantId);
      });
      if (hasBlockedParticipant) {
        return RoomJoinResult.failure(
          'You cannot join while a blocked user is in this room.',
          excludedUserIds: excludedUserIds,
        );
      }
    }

    final isLocked = _asBool(roomDoc.data()?['isLocked']);
    if (isLocked) {
      return RoomJoinResult.failure(
        'Room is locked by host.',
        excludedUserIds: excludedUserIds,
      );
    }

    final participantRef = _roomSessionGateway.participantRef(
      normalizedRoomId,
      normalizedUserId,
    );
    final memberRef = _roomSessionGateway.memberRef(
      normalizedRoomId,
      normalizedUserId,
    );
    await traceFirestoreRead(
      path: 'rooms/$normalizedRoomId/participants/$normalizedUserId',
      operation: 'get_current_participant',
      roomId: normalizedRoomId,
      userId: normalizedUserId,
      action: participantRef.get,
    );

    final isHostUser = ownerId == normalizedUserId;

    try {
      Future<void> executeJoin(Transaction tx) async {
        final roomSnap =
            await tx.get(_roomSessionGateway.roomRef(normalizedRoomId));
        if (!roomSnap.exists) {
          throw StateError('Room no longer exists');
        }

        final roomData = roomSnap.data()!;
        final audienceIds =
            List<String>.from(roomData['audienceUserIds'] ?? []);
        final stageIds = List<String>.from(roomData['stageUserIds'] ?? []);
        final avatarUrlsById = _asStringMap(
          roomData['participantAvatarUrlsById'],
        );

        if (!isTestAccount &&
            !audienceIds.contains(normalizedUserId) &&
            !stageIds.contains(normalizedUserId)) {
          audienceIds.add(normalizedUserId);
        }

        final currentParticipantSnap = await tx.get(participantRef);
        final currentPhotoUrl = currentParticipantSnap.exists
            ? _asString(currentParticipantSnap.data()?['photoUrl'])
            : '';
        final effectivePhotoUrl = normalizedPhotoUrl.isNotEmpty
            ? normalizedPhotoUrl
            : currentPhotoUrl;
        if (!isTestAccount && effectivePhotoUrl.isNotEmpty) {
          avatarUrlsById[normalizedUserId] = effectivePhotoUrl;
        }

        if (currentParticipantSnap.exists) {
          final pData = currentParticipantSnap.data()!;
          if (pData['isBanned'] == true) {
            throw StateError('You are banned from this room.');
          }

          tx.set(
              participantRef,
              {
                'userId': normalizedUserId,
                'camOn': false,
                'lastActiveAt': FieldValue.serverTimestamp(),
                'userStatus': 'online',
                if (normalizedDisplayName.isNotEmpty)
                  'displayName': normalizedDisplayName,
                if (normalizedPhotoUrl.isNotEmpty)
                  'photoUrl': normalizedPhotoUrl,
                if (isTestAccount) 'isTestAccount': true,
              },
              SetOptions(merge: true));
        } else {
          final participantRole = isHostUser ? 'host' : 'audience';
          tx.set(participantRef, {
            'userId': normalizedUserId,
            'role': participantRole,
            'isMuted': false,
            'isBanned': false,
            'camOn': false,
            'userStatus': 'online',
            if (normalizedDisplayName.isNotEmpty)
              'displayName': normalizedDisplayName,
            if (normalizedPhotoUrl.isNotEmpty) 'photoUrl': normalizedPhotoUrl,
            if (isTestAccount) 'isTestAccount': true,
            'joinedAt': FieldValue.serverTimestamp(),
            'lastActiveAt': FieldValue.serverTimestamp(),
          });
        }

        tx.set(
            memberRef,
            {
              'userId': normalizedUserId,
              'role': isHostUser ? 'owner' : 'member',
              'joinedAt': currentParticipantSnap.exists
                  ? (currentParticipantSnap.data()!['joinedAt'] ??
                      FieldValue.serverTimestamp())
                  : FieldValue.serverTimestamp(),
              'lastActiveAt': FieldValue.serverTimestamp(),
              if (normalizedDisplayName.isNotEmpty)
                'displayName': normalizedDisplayName,
              if (normalizedPhotoUrl.isNotEmpty) 'photoUrl': normalizedPhotoUrl,
              if (isTestAccount) 'isTestAccount': true,
            },
            SetOptions(merge: true));

        final roomUpdate = <String, dynamic>{
          'audienceUserIds': audienceIds,
          'stageUserIds': stageIds,
          'participantAvatarUrlsById': avatarUrlsById,
          'memberCount': audienceIds.length + stageIds.length,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        tx.set(
          _roomSessionGateway.roomRef(normalizedRoomId),
          roomUpdate,
          SetOptions(mergeFields: roomUpdate.keys.toList()),
        );
      }

      if (transaction != null) {
        await executeJoin(transaction);
      } else {
        await _roomSessionGateway.runTransaction(executeJoin);
      }
    } catch (e, stackTrace) {
      final errorMsg = e.toString();
      final isPermissionDenied = errorMsg.contains('permission-denied') ||
          errorMsg.contains('Permission denied') ||
          errorMsg.contains('PERMISSION_DENIED');

      // Enhanced logging for permission errors
      if (isPermissionDenied) {
        debugPrint(
            '[RoomJoinError] Permission-denied during transaction for room=$normalizedRoomId user=$normalizedUserId');
        debugPrint('[RoomJoinError] Full error: $errorMsg');
        debugPrint('[RoomJoinError] Stack: $stackTrace');
      }

      AppTelemetry.logAction(
        domain: 'room',
        action: 'join_transaction_failed',
        message: 'Transaction failed: $e',
        roomId: normalizedRoomId,
        userId: normalizedUserId,
        result: 'error',
      );
      AppTelemetry.updateRoomState(
        roomId: normalizedRoomId,
        joinedUserId: normalizedUserId,
        roomPhase: 'error',
        roomError: isPermissionDenied
            ? 'Permission denied. Room may be restricted or you may not have access.'
            : 'Failed to join room. Please try again.',
      );
      return RoomJoinResult.failure(
        isPermissionDenied
            ? 'Permission denied. Room may be restricted or you may not have access.'
            : 'Failed to join room. Please try again.',
        excludedUserIds: excludedUserIds,
      );
    }

    await _presenceController.setInRoom(normalizedUserId, normalizedRoomId);
    AppTelemetry.updateRoomState(
      roomId: normalizedRoomId,
      joinedUserId: normalizedUserId,
      roomPhase: 'joined',
      roomError: null,
      inRoom: normalizedRoomId,
    );
    AppTelemetry.logAction(
      domain: 'room',
      action: 'join',
      message: 'Room join completed.',
      roomId: normalizedRoomId,
      userId: normalizedUserId,
      result: 'success',
    );
    return RoomJoinResult.success(
      joinedAt: now,
      excludedUserIds: excludedUserIds,
    );
  }

  Future<void> leaveRoom({
    required String roomId,
    required String userId,
    Transaction? transaction,
  }) async {
    final normalizedRoomId = roomId.trim();
    final normalizedUserId = userId.trim();
    if (normalizedRoomId.isEmpty || normalizedUserId.isEmpty) {
      return;
    }

    final roomRef = _roomSessionGateway.roomRef(normalizedRoomId);
    final participantRef = _roomSessionGateway.participantRef(
      normalizedRoomId,
      normalizedUserId,
    );
    final memberRef = _roomSessionGateway.memberRef(
      normalizedRoomId,
      normalizedUserId,
    );

    Future<void> executeLeave(Transaction tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists) return;

      final roomData = roomSnap.data()!;
      final audienceIds = List<String>.from(roomData['audienceUserIds'] ?? []);
      final stageIds = List<String>.from(roomData['stageUserIds'] ?? []);
      final avatarUrlsById = _asStringMap(
        roomData['participantAvatarUrlsById'],
      );

      audienceIds.remove(normalizedUserId);
      stageIds.remove(normalizedUserId);
      avatarUrlsById.remove(normalizedUserId);

      tx.delete(participantRef);
      tx.delete(memberRef);

      final roomUpdate = <String, dynamic>{
        'audienceUserIds': audienceIds,
        'stageUserIds': stageIds,
        'participantAvatarUrlsById': avatarUrlsById,
        'memberCount': audienceIds.length + stageIds.length,
        'updatedAt': FieldValue.serverTimestamp(),
        if (_asString(roomData['hostId']) == normalizedUserId ||
            _asString(roomData['ownerId']) == normalizedUserId) ...{
          'isLive': false,
          'endedAt': FieldValue.serverTimestamp(),
        },
      };
      tx.set(
        roomRef,
        roomUpdate,
        SetOptions(mergeFields: roomUpdate.keys.toList()),
      );
    }

    try {
      if (transaction != null) {
        await executeLeave(transaction);
      } else {
        await _roomSessionGateway.runTransaction(executeLeave);
      }
    } finally {
      await _presenceController.clearInRoom(normalizedUserId);
      AppTelemetry.logAction(
        domain: 'room',
        action: 'leave',
        message: 'Room leave cleanup completed.',
        roomId: normalizedRoomId,
        userId: normalizedUserId,
        result: 'success',
      );
    }
  }

  Future<DateTime> heartbeat({
    required String roomId,
    required String userId,
    DateTime? lastParticipantSyncAt,
    bool forceParticipantSync = false,
  }) async {
    final now = DateTime.now();

    // Throttle heartbeat writes to avoid overwhelming the write channel.
    if (!forceParticipantSync &&
        lastParticipantSyncAt != null &&
        now.difference(lastParticipantSyncAt) < participantSyncInterval) {
      return lastParticipantSyncAt;
    }

    try {
      await traceFirestoreWrite<void>(
        path: 'rooms/$roomId/participants/$userId',
        operation: 'room_heartbeat',
        roomId: roomId,
        userId: userId,
        action: () => _roomSessionGateway
            .participantRef(roomId, userId)
            .update({'lastActiveAt': now, 'userStatus': 'online'}),
      );
    } on FirebaseException catch (e) {
      if (e.code != 'not-found') {
        rethrow;
      }

      final memberRef = _roomSessionGateway.memberRef(roomId, userId);
      final memberSnapshot = await traceFirestoreRead(
        path: 'rooms/$roomId/members/$userId',
        operation: 'recover_member_for_heartbeat',
        roomId: roomId,
        userId: userId,
        action: memberRef.get,
      );
      if (!memberSnapshot.exists) {
        rethrow;
      }

      final memberData = memberSnapshot.data() ?? const <String, dynamic>{};
      final memberRole = _asString(memberData['role'], fallback: 'member');
      final participantRole = _participantRoleFromMemberRole(memberRole);
      final displayName = _asString(memberData['displayName']);
      final photoUrl = _asString(memberData['photoUrl']);

      await traceFirestoreWrite<void>(
        path: 'rooms/$roomId/participants/$userId',
        operation: 'recover_participant_from_member_heartbeat',
        roomId: roomId,
        userId: userId,
        action: () => _roomSessionGateway.participantRef(roomId, userId).set({
          'userId': userId,
          'role': participantRole,
          'isBanned': false,
          'isMuted': false,
          'camOn': false,
          'userStatus': 'online',
          if (displayName.isNotEmpty) 'displayName': displayName,
          if (photoUrl.isNotEmpty) 'photoUrl': photoUrl,
          'joinedAt': memberData['joinedAt'] ?? FieldValue.serverTimestamp(),
          'lastActiveAt': now,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)),
      );
    }

    return now;
  }

  Future<void> setCustomStatus({
    required String roomId,
    required String userId,
    required String? status,
  }) {
    return Future<void>.value();
  }

  Future<void> postSystemEvent({
    required String roomId,
    required String content,
  }) {
    return Future<void>.value();
  }

  Future<void> setTyping({
    required String roomId,
    required String userId,
    required bool isTyping,
  }) async {
    final typingRef = _roomSessionGateway.typingRef(roomId, userId);

    if (isTyping) {
      await typingRef.set({
        'isTyping': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await typingRef.delete();
    }
  }

  Future<void> setSpotlightUser({
    required String roomId,
    required String? userId,
  }) async {
    await traceFirestoreWrite<void>(
      path: 'rooms/$roomId',
      operation: 'set_spotlight_user',
      roomId: roomId,
      userId: userId,
      metadata: <String, Object?>{'spotlightUserId': userId},
      action: () => _roomSessionGateway.roomRef(roomId).update({
        'spotlightUserId': userId == null || userId.trim().isEmpty
            ? FieldValue.delete()
            : userId.trim(),
      }),
    );
  }
}
