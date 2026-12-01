import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:mixvy/core/providers/firebase_providers.dart';
import 'package:mixvy/features/profile/profile_view_providers.dart';
import 'package:mixvy/services/user_gateway.dart';

class _MockUser extends Mock implements User {}

void main() {
  test('base profile loads when only profile_public exists', () async {
    final firestore = FakeFirebaseFirestore();
    final authUser = _MockUser();
    when(() => authUser.uid).thenReturn('viewer-user');
    await firestore.collection('profile_public').doc('legacy-user').set({
      'userId': 'legacy-user',
      'username': 'LegacyUser',
      'bio': 'Migrated public profile',
    });
    final container = ProviderContainer(
      overrides: [
        userGatewayProvider.overrideWithValue(UserGateway(firestore)),
        authStateProvider.overrideWith((ref) => Stream.value(authUser)),
      ],
    );
    addTearDown(container.dispose);

    final payload = await container.read(
      userProfileBaseProvider('legacy-user').future,
    );

    expect(payload.identityExists, isFalse);
    expect(payload.profileData?['username'], 'LegacyUser');
    expect(payload.profileData?['bio'], 'Migrated public profile');
  });

  test('compact profile merges identity and public profile fields', () async {
    final firestore = FakeFirebaseFirestore();
    final authUser = _MockUser();
    when(() => authUser.uid).thenReturn('viewer-user');
    await firestore.collection('users').doc('user-1').set({
      'username': 'IdentityName',
      'displayName': 'Identity Display',
      'photoUrl': 'https://example.test/identity.jpg',
    });
    await firestore.collection('profile_public').doc('user-1').set({
      'userId': 'user-1',
      'displayName': 'Public Display',
      'avatarUrl': 'https://example.test/public.jpg',
      'bio': 'Public bio',
    });
    final container = ProviderContainer(
      overrides: [
        userGatewayProvider.overrideWithValue(UserGateway(firestore)),
        authStateProvider.overrideWith((ref) => Stream.value(authUser)),
      ],
    );
    addTearDown(container.dispose);

    final profile = await container.read(
      userProfileFutureProvider('user-1').future,
    );

    expect(profile.username, 'IdentityName');
    expect(profile.displayName, 'Public Display');
    expect(profile.avatarUrl, 'https://example.test/public.jpg');
    expect(profile.bio, 'Public bio');
  });

  test('profile reads wait for auth and fail while signed out', () async {
    final firestore = FakeFirebaseFirestore();
    final container = ProviderContainer(
      overrides: [
        userGatewayProvider.overrideWithValue(UserGateway(firestore)),
        authStateProvider.overrideWith((ref) => Stream.value(null)),
      ],
    );
    addTearDown(container.dispose);

    await expectLater(
      container.read(userProfileBaseProvider('user-1').future),
      throwsA(isA<StateError>()),
    );
  });
}
