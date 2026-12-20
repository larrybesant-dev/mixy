import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/core/streams/stream_lifecycle_manager.dart';
import 'package:mixvy/features/room/contracts/room_visibility_contract.dart';
import 'package:mixvy/models/room_model.dart';
import 'package:mixvy/services/room_service.dart';

/// Local fake to allow streams to flow regardless of route in tests.
class _FakeLifecycleManager extends ChangeNotifier
    implements StreamLifecycleManager {
  @override
  String get currentRoutePath => '/home';
  @override
  void updateRoute(String routePath) {}
  @override
  bool isRouteActive(List<String> routePrefixes) => true;
  @override
  Stream<T> bind<T>(
          {required String key,
          required Stream<T> Function() create,
          List<String> routePrefixes = const <String>[]}) =>
      create();
  @override
  String buildDedupeKey(
          {required String domain,
          String? userId,
          String? route,
          String? queryHash}) =>
      '$domain|$queryHash';
}

void main() {
  group('RoomService', () {
    late FakeFirebaseFirestore firestore;
    late RoomService service;
    late _FakeLifecycleManager lifecycle;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      lifecycle = _FakeLifecycleManager();
      service = RoomService(
        firestore: firestore,
        lifecycleManager: lifecycle,
      );
    });

    test('createRoom trims input and applies defaults', () async {
      final roomId = await service.createRoom(
        hostId: ' host-1 ',
        name: '  Late Night Vibes  ',
        description: '  chill room  ',
        tags: const <String>[' chill ', ' ', 'music'],
      );

      final doc = await firestore.collection('rooms').doc(roomId).get();
      final data = doc.data()!;

      expect(data['hostId'], 'host-1');
      expect(data['name'], 'Late Night Vibes');
      expect(data['description'], 'chill room');
      expect(data['isLive'], true);
      expect(data['isLocked'], false);
      expect(data['slowModeSeconds'], 0);
      expect(data['subscriberOnly'], false);
      expect(data['creatorId'], isNull);
      expect(data['audienceUserIds'], <String>['host-1']);
      expect(data['tags'], <String>['chill', 'music']);
    });

    test('createRoom marks subscriber lounges with creator authority',
        () async {
      final roomId = await service.createRoom(
        hostId: 'creator-1',
        name: 'Members Lounge',
        isAdult: true,
        subscriberOnly: true,
      );

      final data =
          (await firestore.collection('rooms').doc(roomId).get()).data()!;
      expect(data['subscriberOnly'], true);
      expect(data['creatorId'], 'creator-1');
      expect(data['isAdult'], true);
    });

    test('createRoom rejects empty hostId and name', () async {
      await expectLater(
        () => service.createRoom(hostId: ' ', name: 'ok'),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        () => service.createRoom(hostId: 'host-1', name: '  '),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('getRoomById returns null after a room is deleted', () async {
      final roomRef = firestore.collection('rooms').doc('stale-room');
      await roomRef.set({
        'name': 'Temporary Room',
        'hostId': 'host-1',
        'isLive': true,
      });
      await roomRef.delete();

      expect(await service.getRoomById('stale-room'), isNull);
    });

    test('getLiveRooms returns live rooms ordered by createdAt desc', () async {
      await firestore.collection('rooms').doc('room-1').set({
        'name': 'Room One',
        'hostId': 'host-1',
        'isLive': true,
        'isAdult': false,
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
        'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
      });
      await firestore
          .collection('rooms')
          .doc('room-1')
          .collection('participants')
          .doc('host-1')
          .set({'lastActiveAt': Timestamp.now()});
      await firestore.collection('rooms').doc('room-2').set({
        'name': 'Room Two',
        'hostId': 'host-2',
        'isLive': true,
        'isAdult': false,
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 12)),
        'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 12)),
      });
      await firestore
          .collection('rooms')
          .doc('room-2')
          .collection('participants')
          .doc('host-2')
          .set({'lastActiveAt': Timestamp.now()});
      await firestore.collection('rooms').doc('room-3').set({
        'name': 'Room Three',
        'hostId': 'host-3',
        'isLive': false,
        'isAdult': false,
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 13)),
        'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 13)),
      });

      final rooms = await service.getLiveRooms(limit: 10);

      expect(rooms, hasLength(2));
      expect(rooms.first.id, 'room-2'); // newer createdAt → first
      expect(rooms.last.id, 'room-1');
    });

    test(
      'getLiveRooms excludes adult rooms by default for discovery safety',
      () async {
        await firestore.collection('rooms').doc('public-room').set({
          'name': 'Public Room',
          'hostId': 'host-1',
          'isLive': true,
          'isAdult': false,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
        });
        await firestore
            .collection('rooms')
            .doc('public-room')
            .collection('participants')
            .doc('host-1')
            .set({'lastActiveAt': Timestamp.now()});

        await firestore.collection('rooms').doc('adult-room').set({
          'name': 'Adult Room',
          'hostId': 'host-2',
          'isLive': true,
          'isAdult': true,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
        });
        await firestore
            .collection('rooms')
            .doc('adult-room')
            .collection('participants')
            .doc('host-2')
            .set({'lastActiveAt': Timestamp.now()});

        final rooms = await service.getLiveRooms(limit: 10);

        expect(rooms.map((room) => room.id), contains('public-room'));
        expect(rooms.map((room) => room.id), isNot(contains('adult-room')));
      },
    );

    test(
      'getLiveRooms excludes marked and legacy automated rooms in production',
      () async {
        final now = Timestamp.now();
        final rooms = <String, Map<String, Object?>>{
          'marked-test-room': {
            'name': 'Synthetic Room',
            'hostId': 'automation',
            'hostUsername': 'automation',
            'isLive': true,
            'isTestRoom': true,
            'createdAt': now,
            'updatedAt': now,
            'audienceUserIds': <String>['automation'],
            'stageUserIds': <String>[],
            'memberCount': 1,
          },
          'qa-e2e-123': {
            'name': 'QA e2e temp room 2026-12-09',
            'hostId': 'qa-host',
            'hostUsername': 'qa-e2e',
            'isLive': true,
            'createdAt': now,
            'updatedAt': now,
            'audienceUserIds': <String>['qa-host'],
            'stageUserIds': <String>[],
            'memberCount': 1,
          },
          'audit-room': {
            'name': 'Audit Room 1791866269780',
            'hostId': 'audit-host',
            'isLive': true,
            'createdAt': now,
            'updatedAt': now,
            'audienceUserIds': <String>['audit-host'],
            'stageUserIds': <String>[],
            'memberCount': 1,
          },
          'audio-test-room': {
            'name': 'Audio Test Room',
            'hostId': 'audio-test-host',
            'isLive': true,
            'createdAt': now,
            'updatedAt': now,
            'audienceUserIds': <String>['audio-test-host'],
            'stageUserIds': <String>[],
            'memberCount': 1,
          },
          'testing-room': {
            'name': 'Testing',
            'hostId': 'testing-host',
            'isLive': true,
            'createdAt': now,
            'updatedAt': now,
            'audienceUserIds': <String>['testing-host'],
            'stageUserIds': <String>[],
            'memberCount': 1,
          },
          'real-room': {
            'name': 'Testing New Music',
            'hostId': 'real-host',
            'isLive': true,
            'createdAt': now,
            'updatedAt': now,
            'audienceUserIds': <String>['real-host'],
            'stageUserIds': <String>[],
            'memberCount': 1,
          },
        };

        for (final entry in rooms.entries) {
          await firestore.collection('rooms').doc(entry.key).set(entry.value);
        }

        final visibleRooms = await service.getLiveRooms(limit: 10);
        final visibleIds = visibleRooms.map((room) => room.id);

        expect(visibleIds, contains('real-room'));
        expect(visibleIds, isNot(contains('marked-test-room')));
        expect(visibleIds, isNot(contains('qa-e2e-123')));
        expect(visibleIds, isNot(contains('audit-room')));
        expect(visibleIds, isNot(contains('audio-test-room')));
        expect(visibleIds, isNot(contains('testing-room')));
      },
    );

    test(
      'getLiveRooms still includes legacy live rooms missing isAdult',
      () async {
        await firestore.collection('rooms').doc('legacy-room').set({
          'name': 'Legacy Room',
          'hostId': 'legacy-host',
          'isLive': true,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 8)),
        });
        await firestore
            .collection('rooms')
            .doc('legacy-room')
            .collection('participants')
            .doc('legacy-host')
            .set({'lastActiveAt': Timestamp.now()});

        final rooms = await service.getLiveRooms(limit: 10);

        expect(rooms.map((room) => room.id), contains('legacy-room'));
      },
    );

    test(
      'getLiveRooms keeps real active rooms visible when heartbeat sync lags',
      () async {
        await firestore.collection('rooms').doc('room-realtime').set({
          'name': 'Realtime Room',
          'hostId': 'host-rt',
          'isLive': true,
          'isAdult': false,
          'memberCount': 3,
          'stageUserIds': <String>['host-rt'],
          'audienceUserIds': <String>['user-2', 'user-3'],
          'updatedAt': Timestamp.now(),
        });

        final rooms = await service.getLiveRooms(limit: 10);

        expect(rooms.map((room) => room.id), contains('room-realtime'));
        expect(
          rooms.firstWhere((room) => room.id == 'room-realtime').memberCount,
          3,
        );
      },
    );

    test('getRecommendedLiveRooms boosts friend-hosted rooms', () async {
      await firestore.collection('rooms').doc('room-friend').set({
        'name': 'Friend Room',
        'hostId': 'friend-1',
        'isLive': true,
        'isAdult': false,
        'memberCount': 1,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['friend-1'],
        'isLocked': false,
        'updatedAt': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(minutes: 30)),
        ),
      });
      await firestore
          .collection('rooms')
          .doc('room-friend')
          .collection('participants')
          .doc('friend-1')
          .set({'lastActiveAt': Timestamp.now()});
      await firestore.collection('rooms').doc('room-busy').set({
        'name': 'Busy Room',
        'hostId': 'host-2',
        'isLive': true,
        'isAdult': false,
        'memberCount': 18,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['host-2'],
        'isLocked': false,
        'updatedAt': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      });
      await firestore
          .collection('rooms')
          .doc('room-busy')
          .collection('participants')
          .doc('host-2')
          .set({'lastActiveAt': Timestamp.now()});

      final rooms = await service.getRecommendedLiveRooms(
        limit: 2,
        friendIds: const <String>{'friend-1'},
      );

      expect(rooms, hasLength(2));
      expect(rooms.first.id, 'room-friend');
    });

    test('getRecommendedLiveRooms excludes blocked hosts', () async {
      await firestore.collection('rooms').doc('room-a').set({
        'name': 'Room A',
        'hostId': 'blocked-host',
        'isLive': true,
        'isAdult': false,
        'memberCount': 10,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['blocked-host'],
        'isLocked': false,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      });
      await firestore
          .collection('rooms')
          .doc('room-a')
          .collection('participants')
          .doc('blocked-host')
          .set({'lastActiveAt': Timestamp.now()});
      await firestore.collection('rooms').doc('room-b').set({
        'name': 'Room B',
        'hostId': 'safe-host',
        'isLive': true,
        'isAdult': false,
        'memberCount': 3,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['safe-host'],
        'isLocked': false,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      });
      await firestore
          .collection('rooms')
          .doc('room-b')
          .collection('participants')
          .doc('safe-host')
          .set({'lastActiveAt': Timestamp.now()});

      final rooms = await service.getRecommendedLiveRooms(
        limit: 10,
        excludedHostIds: const <String>{'blocked-host'},
      );

      expect(rooms.map((room) => room.id), isNot(contains('room-a')));
      expect(rooms.map((room) => room.id), contains('room-b'));
    });

    test(
      'getRecommendedLiveRooms drops rooms without a fresh heartbeat and uses live counts',
      () async {
        await firestore.collection('rooms').doc('stale-room').set({
          'name': 'Stale Room',
          'hostId': 'host-stale',
          'isLive': true,
          'isAdult': false,
          'memberCount': 18,
          'stageUserIds': <String>[],
          'audienceUserIds': <String>['host-stale'],
          'isLocked': false,
          'updatedAt': Timestamp.fromDate(DateTime.now()),
        });
        await firestore
            .collection('rooms')
            .doc('stale-room')
            .collection('participants')
            .doc('host-stale')
            .set({
          'lastActiveAt': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 2)),
          ),
        });
        await firestore.collection('rooms').doc('live-room').set({
          'name': 'Live Room',
          'hostId': 'host-live',
          'isLive': true,
          'isAdult': false,
          'memberCount': 18,
          'stageUserIds': <String>[],
          'audienceUserIds': <String>['host-live', 'guest-live'],
          'isLocked': false,
          'updatedAt': Timestamp.fromDate(DateTime.now()),
        });
        final liveParticipants = firestore
            .collection('rooms')
            .doc('live-room')
            .collection('participants');
        await liveParticipants.doc('host-live').set({
          'lastActiveAt': Timestamp.now(),
        });
        await liveParticipants.doc('guest-live').set({
          'lastActiveAt': Timestamp.now(),
        });
        await liveParticipants.doc('idle-user').set({
          'lastActiveAt': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 1)),
          ),
        });

        final rooms = await service.getRecommendedLiveRooms(limit: 10);

        expect(rooms.map((room) => room.id), ['live-room']);
        expect(rooms.single.memberCount, 2);
      },
    );

    test(
      'getLiveRooms can exclude adult rooms for public discovery queries',
      () async {
        await firestore.collection('rooms').doc('public-room').set({
          'name': 'Public Room',
          'hostId': 'host-1',
          'isLive': true,
          'isAdult': false,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
        });
        await firestore
            .collection('rooms')
            .doc('public-room')
            .collection('participants')
            .doc('host-1')
            .set({'lastActiveAt': Timestamp.now()});

        await firestore.collection('rooms').doc('adult-room').set({
          'name': 'Adult Room',
          'hostId': 'host-2',
          'isLive': true,
          'isAdult': true,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
        });
        await firestore
            .collection('rooms')
            .doc('adult-room')
            .collection('participants')
            .doc('host-2')
            .set({'lastActiveAt': Timestamp.now()});

        final rooms = await service.getLiveRooms(
          limit: 10,
          includeAdultRooms: false,
        );

        expect(rooms.map((room) => room.id), contains('public-room'));
        expect(rooms.map((room) => room.id), isNot(contains('adult-room')));
      },
    );

    test(
      'watchLiveRooms keeps recently seen rooms visible through a transient live gap',
      () async {
        await firestore.collection('rooms').doc('room-a').set({
          'name': 'Room A',
          'hostId': 'host-a',
          'isLive': true,
          'isAdult': false,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
        });
        await firestore.collection('rooms').doc('room-b').set({
          'name': 'Room B',
          'hostId': 'host-b',
          'isLive': true,
          'isAdult': false,
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 10)),
        });
        await firestore
            .collection('rooms')
            .doc('room-a')
            .collection('participants')
            .doc('host-a')
            .set({'lastActiveAt': Timestamp.now()});
        await firestore
            .collection('rooms')
            .doc('room-b')
            .collection('participants')
            .doc('host-b')
            .set({'lastActiveAt': Timestamp.now()});

        final emissions = <List<RoomModel>>[];
        final sub = service.watchLiveRooms(limit: 10).listen(emissions.add);
        addTearDown(sub.cancel);

        // Allow initial emission to settle
        await Future<void>.delayed(const Duration(milliseconds: 500));

        await firestore.collection('rooms').doc('room-b').set({
          'isLive': false,
          'updatedAt': Timestamp.now(),
        }, SetOptions(merge: true));

        // Allow debounce window and classification to finish
        await Future<void>.delayed(const Duration(milliseconds: 1000));

        expect(emissions, isNotEmpty);
        // Stabilized stream should keep room-b for the grace window duration
        expect(emissions.last.map((room) => room.id), contains('room-b'));
      },
    );

    test(
      'watchLiveRooms clears stale audience count when membership is empty',
      () async {
        await firestore.collection('rooms').doc('room-a').set({
          'name': 'Room A',
          'hostId': 'host-a',
          'isLive': true,
          'isAdult': false,
          'memberCount': 5,
          'stageUserIds': <String>['host-a'],
          'audienceUserIds': <String>['u-1', 'u-2', 'u-3', 'u-4'],
          'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
          'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9)),
        });
        await firestore
            .collection('rooms')
            .doc('room-a')
            .collection('participants')
            .doc('host-a')
            .set({'lastActiveAt': Timestamp.now()});

        final emissions = <List<RoomModel>>[];
        final sub = service.watchLiveRooms(limit: 10).listen(emissions.add);
        addTearDown(sub.cancel);

        await Future<void>.delayed(const Duration(milliseconds: 500));
        await firestore.collection('rooms').doc('room-a').set({
          'memberCount': 0,
          'stageUserIds': <String>[],
          'audienceUserIds': <String>[],
          'updatedAt': Timestamp.now(),
        }, SetOptions(merge: true));

        await Future<void>.delayed(const Duration(milliseconds: 1000));

        expect(emissions, isNotEmpty);
        expect(emissions.last.single.memberCount, 0);
      },
    );

    test(
      'watchLiveRooms recovers after snapshot processing fails',
      () async {
        var resolverCalls = 0;
        service = RoomService(
          firestore: firestore,
          lifecycleManager: lifecycle,
          visibilityWindowsResolver: () {
            resolverCalls += 1;
            if (resolverCalls == 1) {
              throw StateError('malformed snapshot');
            }
            return RoomVisibilityWindows.defaults;
          },
        );
        await firestore.collection('rooms').doc('recovery-room').set({
          'name': 'Recovery Room',
          'hostId': 'host-recovery',
          'isLive': true,
          'isAdult': false,
          'createdAt': Timestamp.now(),
          'updatedAt': Timestamp.now(),
        });
        await firestore
            .collection('rooms')
            .doc('recovery-room')
            .collection('participants')
            .doc('host-recovery')
            .set({'lastActiveAt': Timestamp.now()});

        final emissions = <List<RoomModel>>[];
        final sub = service.watchLiveRooms(limit: 10).listen(emissions.add);
        addTearDown(sub.cancel);
        await Future<void>.delayed(const Duration(milliseconds: 300));

        await firestore.collection('rooms').doc('recovery-room').set({
          'updatedAt': Timestamp.now(),
        }, SetOptions(merge: true));
        await Future<void>.delayed(const Duration(milliseconds: 500));

        expect(resolverCalls, greaterThanOrEqualTo(2));
        expect(emissions, isNotEmpty);
        expect(emissions.last.single.id, 'recovery-room');
      },
    );

    test('getRecommendationReason returns social and popularity labels', () {
      final friendHostedRoom = RoomModel(
        id: 'room-1',
        name: 'Friend Room',
        hostId: 'friend-1',
        memberCount: 1,
      );
      final popularRoom = RoomModel(
        id: 'room-2',
        name: 'Popular Room',
        hostId: 'host-2',
        memberCount: 50,
      );

      final friendReason = service.getRecommendationReason(
        friendHostedRoom,
        friendIds: const <String>{'friend-1'},
      );
      final popularReason = service.getRecommendationReason(popularRoom);

      expect(friendReason, 'Friend is hosting');
      expect(popularReason, 'Popular right now');
    });

    test(
      'getRecommendationTier classifies rooms by social/popularity/recency',
      () {
        final friendRoom = RoomModel(
          id: 'room-f',
          name: 'Friend Room',
          hostId: 'friend-1',
        );
        final hotRoom = RoomModel(
          id: 'room-h',
          name: 'Hot Room',
          hostId: 'host-2',
          memberCount: 30,
        );
        final freshRoom = RoomModel(
          id: 'room-r',
          name: 'Fresh Room',
          hostId: 'host-3',
          updatedAt: Timestamp.fromDate(
            DateTime.now().subtract(const Duration(minutes: 10)),
          ),
        );
        final liveRoom = RoomModel(
          id: 'room-l',
          name: 'Live Room',
          hostId: 'host-4',
          updatedAt: Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 3)),
          ),
        );

        expect(
          service.getRecommendationTier(
            friendRoom,
            friendIds: const <String>{'friend-1'},
          ),
          'Friends',
        );
        expect(service.getRecommendationTier(hotRoom), 'Hot');
        expect(service.getRecommendationTier(freshRoom), 'Fresh');
        expect(service.getRecommendationTier(liveRoom), 'Live');
      },
    );

    test('watchRoomById returns null stream for empty id', () async {
      final result = await service.watchRoomById('   ').first;
      expect(result, isNull);
    });

    test('setRoomLiveStatus trims room id before update', () async {
      await firestore.collection('rooms').doc('room-1').set({
        'name': 'Room One',
        'hostId': 'host-1',
        'isLive': false,
      });

      await service.setRoomLiveStatus(' room-1 ', isLive: true);

      final updated = await firestore.collection('rooms').doc('room-1').get();
      expect(updated.data()?['isLive'], true);
    });

    test('updateRoom preserves immutable room fields', () async {
      final originalCreatedAt = Timestamp.fromDate(DateTime(2026, 1, 1));
      await firestore.collection('rooms').doc('legacy-room').set({
        'name': 'Original Room',
        'hostId': 'host-1',
        'isLive': true,
        'isTestRoom': true,
        'createdAt': originalCreatedAt,
      });

      await service.updateRoom(
        RoomModel(
          id: 'legacy-room',
          name: 'Updated Room',
          hostId: 'host-1',
          isLive: true,
          isTestRoom: false,
          createdAt: Timestamp.fromDate(DateTime(2026, 2, 1)),
        ),
      );

      final updated =
          await firestore.collection('rooms').doc('legacy-room').get();
      expect(updated.data()?['name'], 'Updated Room');
      expect(updated.data()?['isTestRoom'], true);
      expect(updated.data()?['createdAt'], originalCreatedAt);
    });

    test('deleteRoom trims room id before delete', () async {
      await firestore.collection('rooms').doc('room-1').set({
        'name': 'Room One',
        'hostId': 'host-1',
        'isLive': true,
      });

      await service.deleteRoom(' room-1 ');

      final deleted = await firestore.collection('rooms').doc('room-1').get();
      expect(deleted.exists, isFalse);
    });

    test('getRoomById returns null for empty id', () async {
      final result = await service.getRoomById('   ');
      expect(result, isNull);
    });
  });
}
