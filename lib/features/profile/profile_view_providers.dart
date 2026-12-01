import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_providers.dart';
import '../../services/presence_repository.dart';
import '../../services/user_gateway.dart';
import '../../models/user_presence.dart';
import '../../models/user_profile.dart';

class UserProfileBasePayload {
  const UserProfileBasePayload({
    required this.profileData,
    required this.identityExists,
    required this.privacy,
  });

  final Map<String, dynamic>? profileData;
  final bool identityExists;
  final Map<String, dynamic> privacy;
}

final userProfileBaseProvider = FutureProvider.autoDispose
    .family<UserProfileBasePayload, String>((ref, profileUserId) async {
  final userGateway = ref.watch(userGatewayProvider);
  final authUser = await ref.watch(authStateProvider.future);
  if (authUser == null) {
    throw StateError('Authentication required to load user profile.');
  }
  final viewerId = authUser.uid;
  final normalizedUserId = profileUserId.trim();

  final profileSnapshots = await Future.wait([
    userGateway.getUser(normalizedUserId),
    userGateway.getPublicProfile(normalizedUserId),
  ]);
  final userSnapshot = profileSnapshots[0];
  final publicProfileSnapshot = profileSnapshots[1];
  final identityData = userSnapshot.data();
  final publicProfileData = publicProfileSnapshot.data();
  final profileData = identityData == null && publicProfileData == null
      ? null
      : <String, dynamic>{
          ...?identityData,
          ...?publicProfileData,
          'id': normalizedUserId,
        };

  Map<String, dynamic> privacyData = const <String, dynamic>{};
  if (viewerId == normalizedUserId) {
    final privacySnapshot = await userGateway.getUserPrivacySettings(
      normalizedUserId,
    );
    privacyData = privacySnapshot.data() ?? const <String, dynamic>{};
  }

  return UserProfileBasePayload(
    profileData: profileData,
    identityExists: userSnapshot.exists,
    privacy: privacyData,
  );
});

/// A Riverpod stream provider that watches changes to a user's presence node in Firestore.
final userPresenceStreamProvider =
    StreamProvider.autoDispose.family<UserPresence, String>((ref, userId) {
  final repository = ref.watch(presenceRepositoryProvider);
  return repository.watchUserPresence(userId).map((presence) {
    return UserPresence(
      isOnline: presence.online,
      lastSeen: presence.lastSeen,
      currentRoomId: presence.roomId,
    );
  });
});

/// A Riverpod future provider that fetches a user's profile metadata.
final userProfileFutureProvider =
    FutureProvider.autoDispose.family<UserProfile, String>((ref, userId) async {
  final userGateway = ref.watch(userGatewayProvider);
  final authUser = await ref.watch(authStateProvider.future);
  if (authUser == null) {
    throw StateError('Authentication required to load user profile.');
  }
  final normalizedUserId = userId.trim();
  final snapshots = await Future.wait([
    userGateway.getUser(normalizedUserId),
    userGateway.getPublicProfile(normalizedUserId),
  ]);
  final identityData = snapshots[0].data();
  final publicProfileData = snapshots[1].data();
  if (identityData == null && publicProfileData == null) {
    throw Exception('User profile not found');
  }
  return UserProfile.fromJson(
    <String, dynamic>{...?identityData, ...?publicProfileData},
    normalizedUserId,
  );
});
