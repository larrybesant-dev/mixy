import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_providers.dart';
import '../../features/auth/controllers/auth_controller.dart';
import '../../features/feed/providers/user_providers.dart' as feed_user;
import '../../features/profile/profile_controller.dart';
import '../../models/user_model.dart';

bool isAnonymousDisplayName(String value) {
  final normalized = value.trim();
  final generatedHandlePattern = RegExp(r'^(User|Guest|Member) [A-Z0-9]{1,4}$');
  final opaqueIdPattern = RegExp(r'^[A-Za-z0-9_-]{20,}$');
  return normalized.isEmpty ||
      normalized == 'MixVy User' ||
      normalized == 'MixVy Member' ||
      generatedHandlePattern.hasMatch(normalized) ||
      opaqueIdPattern.hasMatch(normalized);
}

String getDisplayName({
  required String uid,
  String? resolvedDisplayName,
  String? profileUsername,
  String? authDisplayName,
  String? fallbackName,
}) {
  final normalizedResolved = resolvedDisplayName?.trim() ?? '';
  if (normalizedResolved.isNotEmpty &&
      !isAnonymousDisplayName(normalizedResolved)) {
    return normalizedResolved;
  }

  final normalizedFallback = fallbackName?.trim() ?? '';
  if (normalizedFallback.isNotEmpty &&
      !isAnonymousDisplayName(normalizedFallback)) {
    return normalizedFallback;
  }

  return resolvePublicUsername(
    uid: uid,
    profileUsername: profileUsername,
    authDisplayName: authDisplayName,
  );
}

String resolvePublicUsername({
  required String uid,
  String? profileUsername,
  String? authDisplayName,
}) {
  final normalizedUid = uid.trim();
  final normalizedProfile = profileUsername?.trim() ?? '';
  final normalizedAuthDisplayName = authDisplayName?.trim() ?? '';

  if (normalizedProfile.isNotEmpty &&
      !isAnonymousDisplayName(normalizedProfile)) {
    return normalizedProfile;
  }

  if (normalizedAuthDisplayName.isNotEmpty &&
      !isAnonymousDisplayName(normalizedAuthDisplayName)) {
    return normalizedAuthDisplayName;
  }

  if (normalizedUid.isEmpty) {
    return 'MixVy Member';
  }

  final compactUid =
      normalizedUid.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  final suffix = compactUid.isEmpty
      ? ''
      : compactUid.substring(0, compactUid.length < 4 ? compactUid.length : 4);
  return suffix.isEmpty ? 'MixVy Member' : 'Member $suffix';
}

/// Provides the current authenticated user with a resolved public username.
///
/// This provider orchestrates data from these sources:
/// 1. **AuthController**: Authentication state + UID
/// 2. **ProfileController**: Cached profile data (username, email, avatar)
/// 3. **Firestore profile**: Persisted user profile fallback
///
/// The username priority is:
/// - username from ProfileController
/// - persisted Firestore username
/// - email handle
/// - UID-based fallback
///
/// This ensures the router always has a complete, non-placeholder displayName
/// before navigation is allowed.
final userProvider = Provider<UserModel?>((ref) {
  final authState = ref.watch(authControllerProvider);
  final profileState = ref.watch(profileControllerProvider);

  final uid = authState.uid;
  if (uid == null || uid.isEmpty) {
    return null;
  }

  final persistedProfile = ref.watch(feed_user.userProvider(uid)).valueOrNull;

  final profileUsername = profileState.username?.trim() ?? '';
  final profileEmail = profileState.email?.trim() ?? '';

  final resolvedUsername = getDisplayName(
    uid: uid,
    profileUsername: profileUsername.isNotEmpty
        ? profileUsername
        : persistedProfile?.username,
  );

  // Use avatar if it belongs to the current user.
  final profileAvatarFromState =
      (profileState.userId == uid || profileState.userId == null) &&
              (profileState.avatarUrl?.isNotEmpty == true)
          ? profileState.avatarUrl
          : persistedProfile?.avatarUrl;
  final authUser = ref.watch(firebaseAuthProvider).currentUser;
  final authPhotoUrl = authUser?.uid == uid ? authUser?.photoURL : null;
  final profileAvatar = profileAvatarFromState ??
      (authPhotoUrl?.isNotEmpty == true ? authPhotoUrl : null);

  return UserModel(
    id: uid,
    email:
        profileEmail.isNotEmpty ? profileEmail : persistedProfile?.email ?? '',
    username: resolvedUsername,
    avatarUrl: profileAvatar,
    createdAt: persistedProfile?.createdAt ?? DateTime.now(),
    statusMessage: persistedProfile?.statusMessage,
    messengerStatus: persistedProfile?.messengerStatus ?? 'online',
  );
});
