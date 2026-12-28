import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:mixvy/core/theme.dart';
import 'package:mixvy/features/messaging/models/message_model.dart';
import 'package:mixvy/features/room/presentation/live_room_screen.dart';
import 'package:mixvy/features/room/providers/message_providers.dart';
import 'package:mixvy/features/room/providers/room_firestore_provider.dart';
import 'package:mixvy/features/room/providers/participant_providers.dart';
import 'package:mixvy/features/room/providers/host_provider.dart';
import 'package:mixvy/features/room/providers/room_session_provider.dart';
import 'package:mixvy/features/room/providers/room_webrtc_provider.dart';
import 'package:mixvy/features/room/providers/webrtc_latency_provider.dart';
import 'package:mixvy/features/room/services/room_session_service.dart';
import 'package:mixvy/models/room_participant_model.dart';
import 'package:mixvy/models/user_model.dart';
import 'package:mixvy/presentation/providers/user_provider.dart';
import 'package:mixvy/services/connection_health_check.dart';
import 'package:mixvy/services/connection_recovery_handler.dart';
import 'package:mixvy/services/presence_controller.dart';
import 'package:mixvy/services/rtc_room_service.dart';
import 'package:mixvy/services/room_session_gateway.dart';
import 'test_helpers.dart';

class _MockRtcRoomService extends Mock implements RtcRoomService {}

class _StubPresenceController extends PresenceController {
  @override
  PresenceControllerState build() => const PresenceControllerState();

  @override
  Future<void> setInRoom(String userId, String roomId) async {}

  @override
  Future<void> clearInRoom(String userId) async {}
}

void main() {
  test('chat auto-scrolls on initial load', () {
    expect(
      shouldAutoScrollRoomChat(
        isInitialLoad: true,
        pixels: 0,
        maxScrollExtent: 1000,
      ),
      isTrue,
    );
  });

  test('chat auto-scrolls only when already near the bottom', () {
    expect(
      shouldAutoScrollRoomChat(
        isInitialLoad: false,
        pixels: 925,
        maxScrollExtent: 1000,
      ),
      isTrue,
    );
    expect(
      shouldAutoScrollRoomChat(
        isInitialLoad: false,
        pixels: 850,
        maxScrollExtent: 1000,
      ),
      isFalse,
    );
  });

  testWidgets('room artwork fills the live stage behind a dark overlay', (
    WidgetTester tester,
  ) async {
    const artworkUrl = 'https://example.com/circle-networks.png';

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 800,
          height: 600,
          child: RoomStageBackground(
            imageUrl: artworkUrl,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(
      find.byKey(const ValueKey('room-stage-background-image')),
    );
    final provider = image.image as NetworkImage;

    expect(provider.url, artworkUrl);
    expect(image.fit, BoxFit.cover);
    expect(
      find.byKey(const ValueKey('room-stage-background-overlay')),
      findsOneWidget,
    );
  });

  testWidgets('room stage keeps its fallback when no artwork is set', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RoomStageBackground(
          imageUrl: null,
          child: SizedBox.expand(),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('room-stage-background-image')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('room-stage-background-overlay')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('room-stage-background-fallback')),
      findsOneWidget,
    );
  });

  test('desktop room defaults to an inviting four-slot layout', () {
    expect(liveRoomDefaultGridSlotCount, 4);
    expect(liveRoomDesktopChatWidth, 272);
    expect(liveRoomDesktopRosterWidth, 176);
  });

  test('room chat filters separate public messages and whispers', () {
    expect(
      roomChatFilterIncludes(RoomChatFilter.all, isWhisper: false),
      isTrue,
    );
    expect(
      roomChatFilterIncludes(RoomChatFilter.all, isWhisper: true),
      isTrue,
    );
    expect(
      roomChatFilterIncludes(RoomChatFilter.room, isWhisper: false),
      isTrue,
    );
    expect(
      roomChatFilterIncludes(RoomChatFilter.room, isWhisper: true),
      isFalse,
    );
    expect(
      roomChatFilterIncludes(RoomChatFilter.whispers, isWhisper: false),
      isFalse,
    );
    expect(
      roomChatFilterIncludes(RoomChatFilter.whispers, isWhisper: true),
      isTrue,
    );
  });

  test('automatic camera grid grows only when cameras join', () {
    expect(liveRoomAutomaticGridSlotCount(0), 4);
    expect(liveRoomAutomaticGridSlotCount(4), 4);
    expect(liveRoomAutomaticGridSlotCount(5), 8);
    expect(liveRoomAutomaticGridSlotCount(9), 12);
    expect(liveRoomAutomaticGridSlotCount(13), 16);
    expect(liveRoomAutomaticGridSlotCount(17), 20);
  });

  test('camera presets use fitted desktop matrices', () {
    expect(liveRoomGridColumnCount(4, 680), 2);
    expect(liveRoomGridColumnCount(8, 680), 4);
    expect(liveRoomGridColumnCount(12, 680), 4);
    expect(liveRoomGridColumnCount(16, 680), 4);
    expect(liveRoomGridColumnCount(20, 680), 5);
  });

  test('camera matrix reduces columns on narrow screens', () {
    expect(liveRoomGridColumnCount(12, 500), 3);
    expect(liveRoomGridColumnCount(12, 350), 2);
  });

  test('live camera grid supports expansion without scrolling', () {
    final source = File(
      'lib/features/room/presentation/live_room_screen.dart',
    ).readAsStringSync();

    expect(source, contains('NeverScrollableScrollPhysics'));
    expect(source, contains("'Return to camera grid'"));
    expect(source, contains(": 'Expand camera'"));
  });

  test('live room identity never falls back to real profile names', () {
    final source = File(
      'lib/features/room/presentation/live_room_screen.dart',
    ).readAsStringSync();
    final resolverStart = source.indexOf(
      'Future<String> _getUserDisplayName(String uid)',
    );
    final resolverEnd = source.indexOf(
      'bool _isPlaceholderIdentity(String value)',
      resolverStart,
    );
    final resolver = source.substring(resolverStart, resolverEnd);

    expect(resolverStart, greaterThanOrEqualTo(0));
    expect(resolverEnd, greaterThan(resolverStart));
    expect(resolver, contains("data?['username']"));
    expect(resolver, isNot(contains("data?['displayName']")));
    expect(resolver, isNot(contains('authUser.displayName')));
  });

  test('live profile name replaces generated room identity', () {
    expect(
      resolveLiveRoomDisplayName(
        userId: 'r4gf-user',
        liveProfileName: 'Real Profile Name',
        sessionName: 'Member R4GF',
        participantName: 'Member R4GF',
      ),
      'Real Profile Name',
    );
  });

  test('room identity uses generated member label only as final fallback', () {
    expect(
      resolveLiveRoomDisplayName(
        userId: 'r4gf-user',
        liveProfileName: '',
        sessionName: 'Member R4GF',
        participantName: 'MixVy Member',
      ),
      liveRoomMemberFallback('r4gf-user'),
    );
  });

  setUpAll(() async {
    await testSetup();
  });

  test('failed RTC join rolls back every partial room join state', () async {
    final firestore = FakeFirebaseFirestore();
    final roomRef = firestore.collection('rooms').doc('room-a');
    await roomRef.set({
      'hostId': 'host-1',
      'ownerId': 'host-1',
      'isAdult': false,
      'isLocked': false,
      'stageUserIds': <String>[],
      'audienceUserIds': <String>[],
      'participantAvatarUrlsById': <String, String>{},
      'memberCount': 0,
    });
    final sessionService = RoomSessionService(
      firestore: firestore,
      roomSessionGateway: RoomSessionGateway(firestore),
      presenceController: _StubPresenceController(),
    );
    final joinResult = await sessionService.joinRoom(
      roomId: 'room-a',
      userId: 'user-1',
      displayName: 'User One',
    );
    expect(joinResult.isSuccess, isTrue);

    final container = ProviderContainer(
      overrides: [
        roomWebRTCProvider.overrideWith(
          (ref, roomId) async => RoomWebRTCState(
            roomId: roomId,
            userId: 'user-1',
            error: 'simulated RTC initialization failure',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final sessionNotifier =
        container.read(roomSessionProvider('room-a').notifier);
    sessionNotifier.updateDisplayName('user-1', 'User One');
    sessionNotifier.setJoined(true);
    container.read(activeRoomIdProvider.notifier).state = 'room-a';
    var rtcRollbackAttempted = false;

    await expectLater(
      completeRoomJoinAfterMembership(
        joinRtc: container
            .read(activeRoomWebRTCProvider('room-a').notifier)
            .joinAsAudience,
        disconnectRtc: () async {
          rtcRollbackAttempted = true;
          await container
              .read(activeRoomWebRTCProvider('room-a').notifier)
              .disconnect();
        },
        leaveMembership: () => sessionService.leaveRoom(
          roomId: 'room-a',
          userId: 'user-1',
        ),
        resetSession: sessionNotifier.reset,
        setActiveRoom: () {
          container.read(activeRoomIdProvider.notifier).state = 'room-a';
        },
        clearActiveRoom: () {
          if (container.read(activeRoomIdProvider) == 'room-a') {
            container.read(activeRoomIdProvider.notifier).state = null;
          }
        },
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('simulated RTC initialization failure'),
        ),
      ),
    );

    expect(rtcRollbackAttempted, isTrue);
    expect(container.read(roomSessionProvider('room-a')).hasJoined, isFalse);
    expect(
      container.read(roomSessionProvider('room-a')).userDisplayNames,
      isEmpty,
    );
    expect(container.read(activeRoomIdProvider), isNull);
    expect(
      (await roomRef.collection('participants').doc('user-1').get()).exists,
      isFalse,
    );
    expect(
      (await roomRef.collection('members').doc('user-1').get()).exists,
      isFalse,
    );
    final room = (await roomRef.get()).data()!;
    expect(room['audienceUserIds'], isEmpty);
    expect(room['memberCount'], 0);
  });

  test('denied mic activation releases the granted seat without success',
      () async {
    var localAudioEnabled = true;
    var rtcAudioEnabled = true;
    var participantMicOn = true;
    var releaseCount = 0;
    var successMessageShown = false;

    final activated = await activateGrantedMicSeat(
      activateAudio: () async => false,
      disableRtcAudio: () async {
        rtcAudioEnabled = false;
      },
      markParticipantMuted: () async {
        participantMicOn = false;
      },
      releaseMic: () async {
        releaseCount++;
      },
      resetLocalAudio: () {
        localAudioEnabled = false;
      },
    );
    if (activated) {
      successMessageShown = true;
    }

    expect(activated, isFalse);
    expect(localAudioEnabled, isFalse);
    expect(rtcAudioEnabled, isFalse);
    expect(participantMicOn, isFalse);
    expect(releaseCount, 1);
    expect(successMessageShown, isFalse);
  });

  test('failed audio publication still releases the granted mic seat',
      () async {
    var localAudioEnabled = true;
    var rtcRollbackCount = 0;
    var releaseCount = 0;

    await expectLater(
      activateGrantedMicSeat(
        activateAudio: () async {
          throw StateError('audio publication failed');
        },
        disableRtcAudio: () async {
          rtcRollbackCount++;
        },
        markParticipantMuted: () async {},
        releaseMic: () async {
          releaseCount++;
        },
        resetLocalAudio: () {
          localAudioEnabled = false;
        },
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'audio publication failed',
        ),
      ),
    );

    expect(localAudioEnabled, isFalse);
    expect(rtcRollbackCount, 1);
    expect(releaseCount, 1);
  });

  testWidgets(
    'rapid back navigation aborts recovery and cleans the room once',
    (tester) async {
      final cleanupCoordinator = RoomCleanupCoordinator();
      final order = <String>[];
      var resetCount = 0;
      var disconnectCount = 0;
      var leaveCount = 0;
      var clearPresenceCount = 0;
      var clearActiveRoomCount = 0;
      late Future<void> cleanupFuture;

      final recoveryHandler = ConnectionRecoveryHandler(
        maxRetries: 3,
        baseDelayMs: 1000,
        onStateChange: (_) {},
      );
      final recoveryFuture = recoveryHandler.beginRecovery(
        onReconnect: () async => throw StateError('offline'),
      );
      await tester.pump();
      expect(recoveryHandler.isRecovering, isTrue);

      Future<void> leaveRoom() {
        cleanupFuture = cleanupCoordinator.run(
          'room-a',
          () => performRoomCleanup(
            resetSession: () {
              resetCount++;
            },
            abortRecovery: () async {
              order.add('abort');
              await recoveryHandler.abort();
            },
            disconnectRtc: () async {
              order.add('disconnect');
              disconnectCount++;
            },
            leaveMembership: () async {
              order.add('leave');
              leaveCount++;
            },
            clearViewerPresence: () async {
              clearPresenceCount++;
            },
            clearActiveRoom: () {
              clearActiveRoomCount++;
            },
          ),
        );
        return cleanupFuture;
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              leading: LiveRoomBackButton(onLeave: leaveRoom),
            ),
          ),
        ),
      );

      final backButton = find.byType(LiveRoomBackButton);
      await tester.tap(backButton);
      await tester.tap(backButton);
      await cleanupFuture;
      await recoveryFuture.timeout(const Duration(milliseconds: 100));

      expect(recoveryHandler.state, RtcConnectionState.idle);
      expect(order, ['abort', 'disconnect', 'leave']);
      expect(resetCount, 1);
      expect(disconnectCount, 1);
      expect(leaveCount, 1);
      expect(clearPresenceCount, 1);
      expect(clearActiveRoomCount, 1);
    },
  );

  test('remote video users are included in the room roster', () {
    final now = DateTime(2026, 1, 1);
    final participants = [
      RoomParticipantModel(
        userId: 'current-user',
        role: 'audience',
        joinedAt: now,
        lastActiveAt: now,
      ),
    ];

    final merged = mergeLiveRoomRemoteCameraParticipants(
      participants: participants,
      remoteCameraUserIds: {'PaW0-user'},
      sessionDisplayNames: const {},
      now: now,
    );

    expect(merged, hasLength(2));
    final remote = merged.singleWhere(
      (participant) => participant.userId == 'PaW0-user',
    );
    expect(remote.camOn, isTrue);
    expect(remote.micOn, isFalse);
    expect(remote.displayName, 'Member PAW0');
  });

  test('remote video users update existing roster entries without duplicates',
      () {
    final now = DateTime(2026, 1, 1);
    final merged = mergeLiveRoomRemoteCameraParticipants(
      participants: [
        RoomParticipantModel(
          userId: 'peer-user',
          role: 'audience',
          displayName: 'Peer',
          camOn: false,
          joinedAt: now,
          lastActiveAt: now,
        ),
      ],
      remoteCameraUserIds: {'peer-user'},
      sessionDisplayNames: const {'peer-user': 'Peer'},
      now: now,
    );

    expect(merged, hasLength(1));
    expect(merged.single.camOn, isTrue);
    expect(merged.single.displayName, 'Peer');
  });

  test('automated test identities are excluded from the live roster', () {
    final now = DateTime(2026, 1, 1);
    final merged = mergeLiveRoomRemoteCameraParticipants(
      participants: [
        RoomParticipantModel(
          userId: 'test-user',
          role: 'audience',
          displayName: 'mixvy-e2e-run-w0',
          joinedAt: now,
          lastActiveAt: now,
        ),
        RoomParticipantModel(
          userId: 'real-user',
          role: 'audience',
          displayName: 'Curve',
          joinedAt: now,
          lastActiveAt: now,
        ),
      ],
      remoteCameraUserIds: {'test-user', 'real-user', 'remote-test'},
      sessionDisplayNames: const {'remote-test': 'mixvy-e2e-run-w1'},
      now: now,
    );

    expect(merged.map((participant) => participant.userId), ['real-user']);
  });

  test('room announcement measures and clips text inside padded bounds', () {
    final source = File(
      'lib/features/room/presentation/live_room_screen.dart',
    ).readAsStringSync();

    expect(source, contains('TextPainter('));
    expect(source, contains('clipBehavior: Clip.hardEdge'));
    expect(source,
        contains('padding: const EdgeInsets.symmetric(horizontal: 12)'));
    expect(source, contains('final end = -textWidth - 12'));
  });

  testWidgets('desktop controls and all camera presets fit without scrolling', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firestore = FakeFirebaseFirestore();
    final rtcService = _MockRtcRoomService();
    when(() => rtcService.remoteUids).thenReturn([]);
    when(() => rtcService.remoteVideoUids).thenReturn([]);
    when(() => rtcService.isSharingSystemAudio).thenReturn(false);
    when(() => rtcService.supportsCameraSwitch).thenReturn(false);
    when(() => rtcService.supportsSystemAudioSharing).thenReturn(false);
    await firestore.collection('rooms').doc('room-a').set({
      'hostId': 'host-1',
      'isLocked': false,
      'slowModeSeconds': 0,
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomFirestoreProvider.overrideWithValue(firestore),
          networkHealthStatusProvider.overrideWith(
            (ref) => Stream.value(
              NetworkHealthStatus(
                latencyMs: 0,
                status: HealthStatus.excellent,
                timestamp: DateTime(2026, 1, 1),
              ),
            ),
          ),
          connectionHealthServiceProvider.overrideWithValue(
            ConnectionHealthCheckService(firestore),
          ),
          presenceControllerProvider.overrideWith(
            () => _StubPresenceController(),
          ),
          userProvider.overrideWithValue(
            UserModel(
              id: 'user-1',
              email: 'user1@mixvy.com',
              username: 'User One',
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
          currentParticipantProvider.overrideWith(
            (ref, params) => Stream.value(
              RoomParticipantModel(
                userId: 'user-1',
                role: 'audience',
                joinedAt: DateTime(2026, 1, 1),
                lastActiveAt: DateTime(2026, 1, 1),
              ),
            ).asBroadcastStream(),
          ),
          participantsStreamProvider.overrideWith(
            (ref, roomId) => Stream<List<RoomParticipantModel>>.value(const [])
                .asBroadcastStream(),
          ),
          participantCountProvider.overrideWith((ref, roomId) => 1),
          roomMessageStreamProvider.overrideWith(
            (ref, roomId) => Stream<List<MessageModel>>.value(
              const [],
            ).asBroadcastStream(),
          ),
          hostProvider.overrideWith(
            (ref, roomId) => Stream.value(Host('host-1')).asBroadcastStream(),
          ),
          coHostsProvider.overrideWith((ref, roomId) => const <Cohost>[]),
          roomSessionProvider.overrideWith((ref, roomId) {
            final notifier = RoomSessionNotifier();
            notifier.setJoined(true);
            return notifier;
          }),
          roomWebRTCProvider.overrideWith(
            (ref, roomId) async => RoomWebRTCState(
              roomId: roomId,
              userId: 'user-1',
              service: rtcService,
            ),
          ),
        ],
        child: const MaterialApp(home: LiveRoomScreen(roomId: 'room-a')),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(LiveRoomScreen), findsOneWidget);
    expect(find.text('Join Queue to Talk'), findsOneWidget);
    expect(find.text('LEAVE'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('room-chat-filter-tabs')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('room-chat-filter-whispers')),
    );
    await tester.pump();
    var selectedFilterLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('room-chat-filter-whispers')),
        matching: find.text('Whispers'),
      ),
    );
    expect(selectedFilterLabel.style?.color, VelvetNoir.primary);
    await tester.tap(
      find.byKey(const ValueKey('room-chat-filter-room')),
    );
    await tester.pump();
    selectedFilterLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('room-chat-filter-room')),
        matching: find.text('Room'),
      ),
    );
    expect(selectedFilterLabel.style?.color, VelvetNoir.primary);
    await tester.tap(
      find.byKey(const ValueKey('room-chat-filter-all')),
    );
    await tester.pump();
    selectedFilterLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('room-chat-filter-all')),
        matching: find.text('All'),
      ),
    );
    expect(selectedFilterLabel.style?.color, VelvetNoir.primary);
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(390, 667));
    await tester.pump();

    final chatInput = find.byKey(const ValueKey('room-chat-input'));
    expect(chatInput, findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-room-controls')), findsOneWidget);
    final controlButtons = find.descendant(
      of: find.byKey(const ValueKey('mobile-room-controls')),
      matching: find.byType(FilledButton),
    );
    expect(controlButtons, findsWidgets);
    for (var i = 0; i < controlButtons.evaluate().length; i++) {
      final rect = tester.getRect(controlButtons.at(i));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(390));
    }
    expect(
        find.byKey(const ValueKey('mobile-room-panel-tabs')), findsOneWidget);
    expect(tester.getRect(chatInput).height, greaterThan(0));
    expect(tester.getBottomLeft(chatInput).dy, lessThanOrEqualTo(667));
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(292, 634));
    await tester.pump();
    expect(find.byKey(const ValueKey('mobile-room-header')), findsOneWidget);
    expect(chatInput, findsOneWidget);
    expect(tester.getRect(chatInput).height, greaterThan(0));
    expect(tester.getBottomLeft(chatInput).dy, lessThanOrEqualTo(634));
    final tabsBottom = tester
        .getBottomLeft(find.byKey(const ValueKey('mobile-room-panel-tabs')));
    expect(
      tester.getTopLeft(chatInput).dy - tabsBottom.dy,
      // The old 220px stage left about 52px for the feed here.
      greaterThanOrEqualTo(88),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Mic Queue'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('mobile-mic-queue-panel')),
      findsOneWidget,
    );
    expect(chatInput, findsNothing);

    await tester.tap(find.text('Chat'));
    await tester.pump();
    expect(chatInput, findsOneWidget);
    expect(tester.getBottomLeft(chatInput).dy, lessThanOrEqualTo(667));
    expect(tester.takeException(), isNull);

    for (final size in [
      const Size(1280, 768),
      const Size(1920, 1080),
      const Size(1228, 500),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pump();
      final filterTabs = find.byKey(
        const ValueKey('room-chat-filter-tabs'),
      );
      expect(filterTabs, findsOneWidget);
      final filterRect = tester.getRect(filterTabs);
      expect(filterRect.left, greaterThanOrEqualTo(0));
      expect(filterRect.right, lessThanOrEqualTo(size.width));
      expect(filterRect.height, 32);
      for (final filter in RoomChatFilter.values) {
        final filterButton = find.byKey(
          ValueKey('room-chat-filter-${filter.name}'),
        );
        expect(filterButton, findsOneWidget);
        final buttonRect = tester.getRect(filterButton);
        expect(buttonRect.left, greaterThanOrEqualTo(filterRect.left));
        expect(buttonRect.right, lessThanOrEqualTo(filterRect.right));
      }
      for (final count in [4, 8, 12, 16, 20, 4]) {
        await tester.tap(find.text('$count'));
        await tester.pump();

        final gridFinder = find.byType(GridView);
        expect(gridFinder, findsOneWidget);
        final grid = tester.widget<GridView>(gridFinder);
        expect(grid.childrenDelegate.estimatedChildCount, count);
        final slots = find.descendant(
          of: gridFinder,
          matching: find.byIcon(Icons.person),
        );
        expect(slots, findsNWidgets(count));
        final viewport = tester.getRect(gridFinder);
        for (final slot in slots.evaluate()) {
          final rect = tester.getRect(find.byWidget(slot.widget));
          expect(rect.left, greaterThanOrEqualTo(viewport.left));
          expect(rect.top, greaterThanOrEqualTo(viewport.top));
          expect(rect.right, lessThanOrEqualTo(viewport.right + 0.01));
          expect(rect.bottom, lessThanOrEqualTo(viewport.bottom + 0.01));
        }
        expect(
          tester.takeException(),
          isNull,
          reason: 'Unexpected layout error at $size with $count camera slots.',
        );
      }
    }
  });

  Future<void> pumpDesktopRoomWithVideoFlag(
    WidgetTester tester, {
    required bool engineCapturing,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1228, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firestore = FakeFirebaseFirestore();
    final rtcService = _MockRtcRoomService();
    when(() => rtcService.remoteUids).thenReturn([]);
    when(() => rtcService.remoteVideoUids).thenReturn([]);
    when(() => rtcService.isSharingSystemAudio).thenReturn(false);
    when(() => rtcService.supportsCameraSwitch).thenReturn(false);
    when(() => rtcService.supportsSystemAudioSharing).thenReturn(false);
    when(() => rtcService.getLocalView()).thenReturn(
      const SizedBox(key: ValueKey('engine-local-view')),
    );
    await firestore.collection('rooms').doc('room-a').set({
      'hostId': 'host-1',
      'isLocked': false,
      'slowModeSeconds': 0,
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomFirestoreProvider.overrideWithValue(firestore),
          networkHealthStatusProvider.overrideWith(
            (ref) => Stream.value(
              NetworkHealthStatus(
                latencyMs: 0,
                status: HealthStatus.excellent,
                timestamp: DateTime(2026, 1, 1),
              ),
            ),
          ),
          connectionHealthServiceProvider.overrideWithValue(
            ConnectionHealthCheckService(firestore),
          ),
          presenceControllerProvider.overrideWith(
            () => _StubPresenceController(),
          ),
          userProvider.overrideWithValue(
            UserModel(
              id: 'user-1',
              email: 'user1@mixvy.com',
              username: 'User One',
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
          currentParticipantProvider.overrideWith(
            (ref, params) => Stream.value(
              RoomParticipantModel(
                userId: 'user-1',
                role: 'audience',
                joinedAt: DateTime(2026, 1, 1),
                lastActiveAt: DateTime(2026, 1, 1),
              ),
            ).asBroadcastStream(),
          ),
          participantsStreamProvider.overrideWith(
            (ref, roomId) => Stream<List<RoomParticipantModel>>.value(const [])
                .asBroadcastStream(),
          ),
          participantCountProvider.overrideWith((ref, roomId) => 1),
          roomMessageStreamProvider.overrideWith(
            (ref, roomId) => Stream<List<MessageModel>>.value(
              const [],
            ).asBroadcastStream(),
          ),
          hostProvider.overrideWith(
            (ref, roomId) => Stream.value(Host('host-1')).asBroadcastStream(),
          ),
          coHostsProvider.overrideWith((ref, roomId) => const <Cohost>[]),
          roomSessionProvider.overrideWith((ref, roomId) {
            final notifier = RoomSessionNotifier();
            notifier.setJoined(true);
            notifier.setVideoEnabled(true);
            return notifier;
          }),
          roomWebRTCProvider.overrideWith(
            (ref, roomId) async => RoomWebRTCState(
              roomId: roomId,
              userId: 'user-1',
              service: rtcService,
              isLocalVideoCapturing: engineCapturing,
            ),
          ),
        ],
        child: const MaterialApp(home: LiveRoomScreen(roomId: 'room-a')),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('stale video flag shows camera off until the engine captures',
      (tester) async {
    await pumpDesktopRoomWithVideoFlag(tester, engineCapturing: false);

    expect(find.text('Video OFF'), findsOneWidget);
    expect(find.text('Video ON'), findsNothing);
    expect(find.text('Camera Off'), findsOneWidget);
    expect(find.byKey(const ValueKey('live-video-local')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('video ON status and local tile follow live engine capture',
      (tester) async {
    await pumpDesktopRoomWithVideoFlag(tester, engineCapturing: true);

    expect(find.text('Video ON'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.byKey(const ValueKey('live-video-local')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing room offers retry and back to rooms', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firestore = FakeFirebaseFirestore();
    final router = GoRouter(
      initialLocation: '/room/deleted-room',
      routes: [
        GoRoute(
          path: '/room/:id',
          builder: (_, state) => LiveRoomScreen(
            roomId: state.pathParameters['id']!,
          ),
        ),
        GoRoute(
          path: '/rooms',
          builder: (_, __) => const Scaffold(body: Text('Rooms browser')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomFirestoreProvider.overrideWithValue(firestore),
          presenceControllerProvider.overrideWith(
            () => _StubPresenceController(),
          ),
          userProvider.overrideWithValue(
            UserModel(
              id: 'user-1',
              email: 'user1@mixvy.com',
              username: 'User One',
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
          currentParticipantProvider.overrideWith(
            (ref, params) => Stream.value(null),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text('Room not found. It may have ended or been removed.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Back to Rooms'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Back to Rooms'), findsOneWidget);

    await tester.tap(find.text('Back to Rooms'));
    await tester.pumpAndSettle();
    expect(find.text('Rooms browser'), findsOneWidget);
  });
}
