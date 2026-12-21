import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mixvy/models/profile_privacy_model.dart';
import 'package:mixvy/models/room_policy_model.dart';
import 'package:mixvy/services/profile_service.dart';
import 'package:mixvy/core/providers/firebase_providers.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'profile_completion.dart';

const _unchangedError = Object();

final profileServiceProvider = Provider<ProfileService>(
  (ref) => ProfileService(firestore: ref.watch(firestoreProvider)),
);

class ProfileState {
  final bool isLoading;
  final String? error, userId, username, email, avatarUrl, coverPhotoUrl, bio, aboutMe, themeId, location, gender, relationshipStatus, vibePrompt, firstDatePrompt, musicTastePrompt, profileAccentColor, profileBgGradientStart, profileBgGradientEnd, profileMusicUrl, profileMusicTitle, introVideoUrl, membershipLevel;
  final int coinBalance, age;
  final List<String> galleryUrls, interests, followers, adultKinks, adultPreferences, adultBoundaries;
  final ProfilePrivacyModel privacy;
  final bool adultModeEnabled, adultConsentAccepted;
  final List<dynamic> adultLookingFor;
  final CamViewPolicy camViewPolicy;

  const ProfileState({
    this.isLoading = false, this.error, this.userId, this.username, this.email, this.avatarUrl,
    this.coverPhotoUrl, this.galleryUrls = const [], this.bio, this.aboutMe, this.themeId = 'midnight',
    this.interests = const [], this.followers = const [], this.adultKinks = const [],
    this.adultPreferences = const [], this.adultBoundaries = const [], this.adultLookingFor = const [],
    this.coinBalance = 0, this.privacy = const ProfilePrivacyModel(), this.adultModeEnabled = false,
    this.adultConsentAccepted = false, this.camViewPolicy = CamViewPolicy.approvedOnly,
    this.age = 0, this.location, this.gender, this.relationshipStatus, this.vibePrompt, 
    this.firstDatePrompt, this.musicTastePrompt, this.profileAccentColor, this.profileBgGradientStart, 
    this.profileBgGradientEnd, this.profileMusicUrl, this.profileMusicTitle, this.introVideoUrl, this.membershipLevel
  });

  ProfileState copyWith({
    bool? isLoading, Object? error = _unchangedError, String? userId, String? username, String? email, String? avatarUrl,
    String? coverPhotoUrl, List<String>? galleryUrls, String? bio, String? aboutMe, String? themeId, 
    List<String>? interests, List<String>? followers, List<String>? adultKinks, List<String>? adultPreferences, 
    List<String>? adultBoundaries, List<dynamic>? adultLookingFor, int? coinBalance, ProfilePrivacyModel? privacy, 
    bool? adultModeEnabled, bool? adultConsentAccepted, CamViewPolicy? camViewPolicy, int? age, String? location, 
    String? gender, String? relationshipStatus, String? vibePrompt, String? firstDatePrompt, String? musicTastePrompt, 
    String? profileAccentColor, String? profileBgGradientStart, String? profileBgGradientEnd, String? profileMusicUrl, 
    String? profileMusicTitle, String? introVideoUrl, String? membershipLevel
  }) {
    return ProfileState(
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unchangedError) ? this.error : error as String?,
      userId: userId ?? this.userId,
      username: username ?? this.username, email: email ?? this.email, avatarUrl: avatarUrl ?? this.avatarUrl,
      coverPhotoUrl: coverPhotoUrl ?? this.coverPhotoUrl, galleryUrls: galleryUrls ?? this.galleryUrls,
      bio: bio ?? this.bio, aboutMe: aboutMe ?? this.aboutMe, themeId: themeId ?? this.themeId,
      interests: interests ?? this.interests, followers: followers ?? this.followers,
      adultKinks: adultKinks ?? this.adultKinks, adultPreferences: adultPreferences ?? this.adultPreferences,
      adultBoundaries: adultBoundaries ?? this.adultBoundaries, adultLookingFor: adultLookingFor ?? this.adultLookingFor,
      coinBalance: coinBalance ?? this.coinBalance, privacy: privacy ?? this.privacy,
      adultModeEnabled: adultModeEnabled ?? this.adultModeEnabled, adultConsentAccepted: adultConsentAccepted ?? this.adultConsentAccepted,
      camViewPolicy: camViewPolicy ?? this.camViewPolicy, age: age ?? this.age, location: location ?? this.location,
      gender: gender ?? this.gender, relationshipStatus: relationshipStatus ?? this.relationshipStatus,
      vibePrompt: vibePrompt ?? this.vibePrompt, firstDatePrompt: firstDatePrompt ?? this.firstDatePrompt,
      musicTastePrompt: musicTastePrompt ?? this.musicTastePrompt, profileAccentColor: profileAccentColor ?? this.profileAccentColor,
      profileBgGradientStart: profileBgGradientStart ?? this.profileBgGradientStart, profileBgGradientEnd: profileBgGradientEnd ?? this.profileBgGradientEnd,
      profileMusicUrl: profileMusicUrl ?? this.profileMusicUrl, profileMusicTitle: profileMusicTitle ?? this.profileMusicTitle,
      introVideoUrl: introVideoUrl ?? this.introVideoUrl, membershipLevel: membershipLevel ?? this.membershipLevel,
    );
  }
}

final profileControllerProvider = NotifierProvider<ProfileController, ProfileState>(ProfileController.new);

class ProfileController extends Notifier<ProfileState> {
  late final ProfileService _profileService;
  Completer<String?>? _restoredUserId;
  bool _disposed = false;

  String? _resolveUserId([String? preferredUserId]) {
    final userId = preferredUserId ??
        ref.read(authControllerProvider).uid ??
        ref.read(firebaseAuthProvider).currentUser?.uid;
    final normalizedUserId = userId?.trim();
    return normalizedUserId == null || normalizedUserId.isEmpty
        ? null
        : normalizedUserId;
  }

  Future<String?> _resolveCurrentUserId() async {
    final userId = _resolveUserId();
    if (userId != null) return userId;

    final restoredUserId = _restoredUserId ??= Completer<String?>();
    final lateUserId = _resolveUserId();
    if (lateUserId != null) {
      return lateUserId;
    }

    try {
      final resolvedUserId = await restoredUserId.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => null,
      );
      if (_disposed) return null;
      final userId = _resolveUserId(resolvedUserId);
      if (userId != null && !restoredUserId.isCompleted) {
        restoredUserId.complete(userId);
      }
      return userId;
    } finally {
      if (restoredUserId.isCompleted &&
          identical(_restoredUserId, restoredUserId)) {
        _restoredUserId = null;
      }
    }
  }

  @override
  ProfileState build() {
    // Corrected to use 'firestoreProvider' from your firebase_providers.dart
    _disposed = false;
    _profileService = ref.read(profileServiceProvider);
    ref.onDispose(() {
      _disposed = true;
      final waiter = _restoredUserId;
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete(null);
      }
      _restoredUserId = null;
    });
    ref.listen<AuthState>(authControllerProvider, (_, next) {
      final restoredUserId = next.uid?.trim();
      final waiter = _restoredUserId;
      if (restoredUserId != null &&
          restoredUserId.isNotEmpty &&
          waiter != null &&
          !waiter.isCompleted) {
        waiter.complete(restoredUserId);
      }
    });
    return const ProfileState();
  }

  Future<void> updateProfile(ProfileState profile) async {
    final userId = _resolveUserId(profile.userId);
    
    if (userId == null || userId.isEmpty) {
      state = state.copyWith(
        isLoading: false, 
        error: 'User ID is required. Please sign in again.'
      );
      return;
    }
    
    state = state.copyWith(isLoading: true, error: null);
    try {
      // Build only user fields allowed by Firestore rules for /users/{uid}.
      final userData = {
        'uid': userId,
        'username': profile.username ?? '',
        'displayName': profile.username ?? '',
        'email': profile.email ?? '',
        'photoUrl': profile.avatarUrl,
        'avatarUrl': profile.avatarUrl,
        'coverPhotoUrl': profile.coverPhotoUrl,
        'galleryUrls': profile.galleryUrls,
        'introVideoUrl': profile.introVideoUrl,
        'bio': profile.bio,
        'aboutMe': profile.aboutMe,
        'isPrivate': profile.privacy.isPrivate,
        'age': profile.age,
        'gender': profile.gender,
        'location': profile.location,
        'relationshipStatus': profile.relationshipStatus,
        'vibePrompt': profile.vibePrompt,
        'firstDatePrompt': profile.firstDatePrompt,
        'musicTastePrompt': profile.musicTastePrompt,
        'interests': profile.interests,
        'themeId': profile.themeId,
        'camViewPolicy': profile.camViewPolicy.name,
        'profileAccentColor': profile.profileAccentColor,
        'profileBgGradientStart': profile.profileBgGradientStart,
        'profileBgGradientEnd': profile.profileBgGradientEnd,
        'profileMusicUrl': profile.profileMusicUrl,
        'profileMusicTitle': profile.profileMusicTitle,
        // Mark profile as complete when username is set
        'isComplete': ProfileCompletion.isProfileComplete(profile),
      };
      
      await _profileService.saveProfile(
        userId: userId, 
        userData: userData, 
        privacy: profile.privacy.isPrivate, 
        adultProfile: profile.adultModeEnabled
      );
      state = profile.copyWith(userId: userId, isLoading: false, error: null);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Profile save failed: $e');
    }
  }

  Future<void> fetchProfile(String? userId) async {
    if (userId == null || userId.isEmpty) {
      state = state.copyWith(error: 'User ID is required');
      return;
    }

    state = state.copyWith(isLoading: true, error: null);
    try {
      final userProfile = await _profileService.loadProfile(userId);
      if (userProfile != null) {
        state = state.copyWith(
          userId: userId,
          username: userProfile.username,
          email: userProfile.email,
          avatarUrl: userProfile.avatarUrl,
          coverPhotoUrl: userProfile.coverPhotoUrl,
          galleryUrls: userProfile.galleryUrls,
          introVideoUrl: userProfile.introVideoUrl,
          aboutMe: userProfile.aboutMe,
          interests: userProfile.interests,
          age: userProfile.age,
          gender: userProfile.gender,
          location: userProfile.location,
          relationshipStatus: userProfile.relationshipStatus,
          vibePrompt: userProfile.vibePrompt,
          firstDatePrompt: userProfile.firstDatePrompt,
          musicTastePrompt: userProfile.musicTastePrompt,
          themeId: userProfile.themeId,
          profileAccentColor: userProfile.profileAccentColor,
          profileBgGradientStart: userProfile.profileBgGradientStart,
          profileBgGradientEnd: userProfile.profileBgGradientEnd,
          profileMusicUrl: userProfile.profileMusicUrl,
          profileMusicTitle: userProfile.profileMusicTitle,
          bio: userProfile.bio,
          isLoading: false,
        );
      } else {
        state = state.copyWith(
          userId: userId,
          isLoading: false,
          error: 'Profile not found',
        );
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to fetch profile: $e',
      );
    }
  }

  Future<void> loadCurrentProfile() async {
    final userId = await _resolveCurrentUserId();
    if (_disposed) return;
    await fetchProfile(userId);
  }

  void updateDraft(ProfileState profile) { state = profile; }
}
