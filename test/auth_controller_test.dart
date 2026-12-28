import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'package:mixvy/core/providers/firebase_providers.dart';
import 'package:mixvy/presentation/screens/google_sign_in_helper.dart';
import 'package:mocktail/mocktail.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mixvy/services/schema_mutation_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'test_helpers.dart';

class _MockSchemaMutationService extends Mock
    implements SchemaMutationService {}

class _MockGoogleSignInHelper extends Mock implements GoogleSignInHelper {}

void main() {
  setUpAll(() async {
    await testSetup();
  });

  group('AuthController', () {
    late ProviderContainer container;
    late User? currentUser;
    late _MockSchemaMutationService mockSchemaMutationService;
    late _MockGoogleSignInHelper mockGoogleSignInHelper;

    setUp(() {
      currentUser = null;
      mockSchemaMutationService = _MockSchemaMutationService();
      mockGoogleSignInHelper = _MockGoogleSignInHelper();
      when(() => mockGoogleSignInHelper.isSupported).thenReturn(true);
      when(
        () => mockGoogleSignInHelper.completePendingRedirectSignIn(),
      ).thenAnswer((_) async {});
      when(() => mockGoogleSignInHelper.signInWithGoogle()).thenAnswer((
        _,
      ) async {
        currentUser = mockUser;
        emitAuthState(mockUser);
      });
      when(
        () => mockSchemaMutationService.createUserProfile(
          user: any(named: 'user'),
          preferredUsername: any(named: 'preferredUsername'),
        ),
      ).thenAnswer((_) async {});
      when(() => mockAuth.currentUser).thenAnswer((_) => currentUser);
      when(
        () => mockAuth.signInWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        currentUser = mockUser;
        emitAuthState(mockUser);
        return mockUserCredential;
      });
      when(
        () => mockAuth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        currentUser = mockUser;
        emitAuthState(mockUser);
        return mockUserCredential;
      });
      when(() => mockAuth.signOut()).thenAnswer((_) async {
        currentUser = null;
        emitAuthState(null);
      });

      container = ProviderContainer(
        overrides: [
          firebaseAuthProvider.overrideWithValue(mockAuth),
          authControllerProvider.overrideWith(
            () => AuthController(
              firestore: mockFirestore,
              unregisterToken: () async {},
              googleSignInHelper: mockGoogleSignInHelper,
              schemaMutationService: mockSchemaMutationService,
            ),
          ),
        ],
      );
    });

    test('login sets user state', () async {
      final controller = container.read(authControllerProvider.notifier);
      await controller.login('test@example.com', 'password');
      final state = container.read(authControllerProvider);
      expect(state.uid, isNotNull);
      expect(state.error, isNull);
    });

    test('auth normalizes email without changing password bytes', () async {
      final controller = container.read(authControllerProvider.notifier);

      await controller.login('  test@example.com  ', ' password ');

      verify(
        () => mockAuth.signInWithEmailAndPassword(
          email: 'test@example.com',
          password: ' password ',
        ),
      ).called(1);
    });

    test('logout clears user state', () async {
      final controller = container.read(authControllerProvider.notifier);
      await controller.login('test@example.com', 'password');
      await controller.logout();
      // Wait for the authStateChanges stream to emit null and update state
      for (int i = 0; i < 20; i++) {
        final state = container.read(authControllerProvider);
        if (state.uid == null) {
          break;
        }
        await Future.delayed(const Duration(milliseconds: 10));
      }
      final state = container.read(authControllerProvider);
      expect(state.uid, isNull);
    });

    test('signup sets user state', () async {
      final controller = container.read(authControllerProvider.notifier);
      await controller.signup('new@example.com', 'password');
      final state = container.read(authControllerProvider);
      expect(state.uid, isNotNull);
      expect(state.error, isNull);
    });

    test('signup creates a profile with a generated identity fallback',
        () async {
      final controller = container.read(authControllerProvider.notifier);

      await controller.signup('new@example.com', 'password');

      verify(
        () => mockSchemaMutationService.createUserProfile(
          user: any(named: 'user'),
          preferredUsername: null,
        ),
      ).called(1);
    });

    test('Google sign-in ensures the user has a discoverable profile',
        () async {
      final controller = container.read(authControllerProvider.notifier);

      await controller.signInWithGoogle();

      verify(
        () => mockSchemaMutationService.createUserProfile(
          user: mockUser,
          preferredUsername: null,
        ),
      ).called(1);
    });

    test('Google sign-in explains unsupported embedded browser environments',
        () async {
      when(() => mockGoogleSignInHelper.signInWithGoogle()).thenThrow(
        FirebaseAuthException(
          code: 'operation-not-supported-in-this-environment',
        ),
      );
      final controller = container.read(authControllerProvider.notifier);

      await controller.signInWithGoogle();

      expect(
        container.read(authControllerProvider).error,
        'OAuth sign-in is not available in embedded browser previews. '
        'Open MixVy in a standard browser window and try again.',
      );
    });

    test('anonymous session is rejected on startup', () async {
      when(() => mockUser.isAnonymous).thenReturn(true);
      currentUser = mockUser;
      when(() => mockAuth.currentUser).thenAnswer((_) => currentUser);

      final localContainer = ProviderContainer(
        overrides: [
          firebaseAuthProvider.overrideWithValue(mockAuth),
          authControllerProvider.overrideWith(
            () => AuthController(
              firestore: mockFirestore,
              unregisterToken: () async {},
              googleSignInHelper: mockGoogleSignInHelper,
              schemaMutationService: mockSchemaMutationService,
            ),
          ),
        ],
      );
      addTearDown(localContainer.dispose);

      localContainer.read(authControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      verify(() => mockAuth.signOut()).called(greaterThanOrEqualTo(1));
    });
  });
}
