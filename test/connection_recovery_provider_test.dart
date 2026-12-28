import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/room/providers/connection_recovery_provider.dart';
import 'package:mixvy/services/connection_recovery_handler.dart';

class _TestConnectionRecoveryNotifier extends ConnectionRecoveryNotifier {
  bool isDisposed = false;

  void markFailed() {
    state = ConnectionRecoveryState(state: RtcConnectionState.failed);
  }

  @override
  void dispose() {
    isDisposed = true;
    super.dispose();
  }
}

class _RecoveryStateView extends ConsumerWidget {
  const _RecoveryStateView({required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recoveryState = ref.watch(connectionRecoveryProvider(roomId));
    if (recoveryState.isFailed) {
      return const Text(
        'Connection failed. Please check your network or try leaving and rejoining.',
      );
    }
    return Text(recoveryState.state.name);
  }
}

void main() {
  test('aborting recovery cancels backoff without reporting failure', () async {
    final states = <RtcConnectionState>[];
    final handler = ConnectionRecoveryHandler(
      maxRetries: 3,
      baseDelayMs: 1000,
      onStateChange: states.add,
    );

    final recovery = handler.beginRecovery(
      onReconnect: () async => throw StateError('offline'),
    );
    await Future<void>.delayed(Duration.zero);
    await handler.abort();
    await recovery.timeout(const Duration(milliseconds: 100));

    expect(handler.state, RtcConnectionState.idle);
    expect(states, isNot(contains(RtcConnectionState.failed)));
  });

  testWidgets(
    'failed recovery state is disposed between rooms',
    (tester) async {
      final activeRoomId = ValueNotifier<String?>('room-a');
      final notifiers = <String, _TestConnectionRecoveryNotifier>{};

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionRecoveryProvider.overrideWith((ref, roomId) {
              final notifier = _TestConnectionRecoveryNotifier();
              notifiers[roomId] = notifier;
              return notifier;
            }),
          ],
          child: MaterialApp(
            home: ValueListenableBuilder<String?>(
              valueListenable: activeRoomId,
              builder: (context, roomId, child) {
                if (roomId == null) return const SizedBox.shrink();
                return _RecoveryStateView(roomId: roomId);
              },
            ),
          ),
        ),
      );

      notifiers['room-a']!.markFailed();
      await tester.pump();
      expect(find.textContaining('Connection failed.'), findsOneWidget);

      activeRoomId.value = null;
      await tester.pump();
      await tester.pump();
      expect(notifiers['room-a']!.isDisposed, isTrue);

      activeRoomId.value = 'room-b';
      await tester.pump();

      expect(notifiers['room-b']!.state.state, RtcConnectionState.idle);
      expect(find.text('idle'), findsOneWidget);
      expect(find.textContaining('Connection failed.'), findsNothing);

      activeRoomId.dispose();
    },
  );
}
