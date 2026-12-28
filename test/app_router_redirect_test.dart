import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/core/routing/redirect_logic.dart';

void main() {
  group('initialRouterLocation', () {
    test('preserves path, query, and fragment from a cold-start URL', () {
      final location = initialRouterLocation(
        '/profile/social?tab=requests#incoming',
      );

      expect(location, '/profile/social?tab=requests#incoming');
    });

    test('uses root when the platform route is empty', () {
      expect(initialRouterLocation(''), '/');
    });
  });

  group('isWatchOnlyRoomPreview', () {
    test('allows only explicit room preview URLs', () {
      expect(
        isWatchOnlyRoomPreview(Uri.parse('/rooms/room/live-1?preview=1')),
        isTrue,
      );
      expect(
        isWatchOnlyRoomPreview(Uri.parse('/rooms/room/live-1')),
        isFalse,
      );
      expect(
        isWatchOnlyRoomPreview(Uri.parse('/rooms/create?preview=1')),
        isFalse,
      );
    });
  });

  group('evaluateAppRedirect', () {
    test('returns null while auth is loading', () {
      final result = evaluateAppRedirect(
        matchedLocation: '/home',
        uid: null,
        authLoading: true,
        legalStateResolved: false,
        hasAcceptedLegal: false,
      );

      expect(result, isNull);
    });

    test('routes signed-out users to auth route', () {
      final result = evaluateAppRedirect(
        matchedLocation: '/home',
        uid: null,
        authLoading: false,
        legalStateResolved: false,
        hasAcceptedLegal: false,
      );

      expect(result, '/auth');
    });

    test('routes signed-in users away from auth route', () {
      final result = evaluateAppRedirect(
        matchedLocation: '/auth',
        uid: 'user-1',
        authLoading: false,
        legalStateResolved: true,
        hasAcceptedLegal: true,
      );

      expect(result, '/home');
    });

    test('keeps signed-in users on non-auth route', () {
      final result = evaluateAppRedirect(
        matchedLocation: '/speed-dating',
        uid: 'user-1',
        authLoading: false,
        legalStateResolved: true,
        hasAcceptedLegal: true,
      );

      expect(result, isNull);
    });

    test('keeps signed-out users on auth route', () {
      final result = evaluateAppRedirect(
        matchedLocation: '/auth',
        uid: null,
        authLoading: false,
        legalStateResolved: false,
        hasAcceptedLegal: false,
      );

      expect(result, isNull);
    });

    test('allows signed-out users to use public information routes', () {
      for (final location in const [
        '/legal/terms',
        '/legal/privacy',
        '/support',
      ]) {
        final result = evaluateAppRedirect(
          matchedLocation: location,
          uid: null,
          authLoading: false,
          legalStateResolved: true,
          hasAcceptedLegal: false,
        );

        expect(result, isNull, reason: location);
      }
    });

    test('routes signed-out users away from onboarding route', () {
      final result = evaluateAppRedirect(
        matchedLocation: '/onboarding',
        uid: null,
        authLoading: false,
        legalStateResolved: false,
        hasAcceptedLegal: false,
      );

      expect(result, '/auth');
    });

    test(
      'keeps authenticated users on non-auth routes regardless of legal state',
      () {
        final result = evaluateAppRedirect(
          matchedLocation: '/speed-dating',
          uid: 'user-1',
          authLoading: false,
          legalStateResolved: false,
          hasAcceptedLegal: false,
        );

        expect(result, isNull);
      },
    );

    test(
      'keeps authenticated users on requested route when signed in',
      () {
        final result = evaluateAppRedirect(
          matchedLocation: '/speed-dating',
          uid: 'user-1',
          authLoading: false,
          legalStateResolved: true,
          hasAcceptedLegal: false,
        );

        expect(result, isNull);
      },
    );
  });
}
