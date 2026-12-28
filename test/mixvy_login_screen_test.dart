import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'package:mixvy/models/room_model.dart';
import 'package:mixvy/presentation/screens/mixvy_login_screen.dart';

class _SignedOutAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        hasResolvedSession: true,
        phase: AuthBootstrapPhase.unauthenticatedStable,
      );
}

void main() {
  test('signed-out landing stream does not invoke private room query',
      () async {
    var invoked = false;

    final rooms = await authLandingRoomStream(
      uid: null,
      authenticatedStream: () {
        invoked = true;
        return Stream.value(
          [RoomModel(id: 'room-1', name: 'Room', hostId: 'host-1')],
        );
      },
    ).first;

    expect(invoked, isFalse);
    expect(rooms, isEmpty);
  });

  testWidgets('auth header remains visible on narrow mobile viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedOutAuthController.new),
        ],
        child: const MaterialApp(home: MixVyLoginScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Log In'), findsOneWidget);
    expect(find.text('Sign Up'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
