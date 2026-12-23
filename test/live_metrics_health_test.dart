import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/room/providers/webrtc_latency_provider.dart';
import 'package:mixvy/features/room/widgets/network_health_widget.dart';
import 'package:mixvy/models/room_model.dart';

void main() {
  test('fresh active participant count overrides stale room member count', () {
    final room = RoomModel.fromJson({
      'name': 'Live room',
      'hostId': 'host',
      'memberCount': 12,
      'activeParticipantCount': 0,
    }, 'room-1');

    expect(room.liveListenerCount, 0);
    expect(room.toJson()['activeParticipantCount'], 0);
  });

  testWidgets('unknown network telemetry never renders zero as excellent',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkHealthStatusProvider.overrideWith(
            (ref) => Stream.value(
              NetworkHealthStatus(
                latencyMs: null,
                status: HealthStatus.unknown,
                timestamp: DateTime(2026, 1, 1),
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: NetworkHealthWidget(showLabel: true),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Measuring'), findsOneWidget);
    expect(find.byTooltip('Network measurement pending'), findsOneWidget);
    expect(find.textContaining('0ms'), findsNothing);
  });
}
