import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'package:mixvy/core/providers/firebase_providers.dart';
import 'package:mixvy/presentation/screens/mixvy_login_screen.dart';
import 'package:mocktail/mocktail.dart';
import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    await testSetup();
  });

  setUp(() {
    when(() => mockAuth.currentUser).thenReturn(null);
    emitAuthState(null);
  });

  testWidgets('login screen exposes signup navigation', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    // Force narrow viewport to use single-column layout
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => const MixVyLoginScreen(),
        ),
        GoRoute(
          path: '/register',
          builder: (context, state) =>
              const Scaffold(body: Text('Register Screen')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firebaseAuthProvider.overrideWithValue(mockAuth),
          authControllerProvider.overrideWith(
            () => AuthController(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    emitAuthState(null);
    await tester.pump();

    expect(tester.takeException(), isNull);
    final headingSemantics = tester.widget<Semantics>(
      find.byKey(const Key('login-heading')),
    );
    expect(headingSemantics.properties.label, 'Welcome back');
    expect(headingSemantics.properties.header, isTrue);
    expect(headingSemantics.properties.headingLevel, 1);
    expect(find.text('CONTINUE WITH GOOGLE'), findsOneWidget);
    expect(find.text('SIGN UP'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
    // Guest mode is not supported — ENTER AS GUEST button does not exist.

    await tester.tap(find.text('SIGN UP'), warnIfMissed: false);

    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Register Screen').evaluate().isNotEmpty) {
        break;
      }
    }

    expect(find.text('Register Screen'), findsOneWidget);

    // Auth controller schedules a short delayed callback; flush it to avoid
    // pending timer failures in CI widget tests.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  });
}
