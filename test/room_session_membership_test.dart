import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/room/services/room_session_service.dart';
import 'package:mixvy/services/presence_controller.dart';
import 'package:mixvy/services/room_session_gateway.dart';

class _FakePresenceController extends PresenceController {
  @override
  PresenceControllerState build() => const PresenceControllerState();

  @override
  Future<void> setInRoom(String userId, String roomId) async {}

  @override
  Future<void> clearInRoom(String userId) async {}
}

RoomSessionService _service(FakeFirebaseFirestore firestore) {
  return RoomSessionService(
    firestore: firestore,
    roomSessionGateway: RoomSessionGateway(firestore),
    presenceController: _FakePresenceController(),
  );
}

void main() {
  group('RoomSessionService membership transactions', () {
    test('keeps UID-keyed avatars synchronized through join and leave',
        () async {
      final firestore = FakeFirebaseFirestore();
      final service = _service(firestore);
      final roomRef = firestore.collection('rooms').doc('room-a');

      await roomRef.set({
        'hostId': 'host-1',
        'ownerId': 'host-1',
        'isAdult': false,
        'isLocked': false,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['listener-1'],
        'participantAvatarUrlsById': <String, String>{
          'listener-1': 'https://example.test/listener.png',
        },
        'memberCount': 1,
      });

      final result = await service.joinRoom(
        roomId: 'room-a',
        userId: 'user-2',
        displayName: 'User Two',
        photoUrl: 'https://example.test/user-2.png',
      );

      expect(result.isSuccess, isTrue);
      var room = (await roomRef.get()).data()!;
      expect(room['audienceUserIds'], <String>['listener-1', 'user-2']);
      expect(room['memberCount'], 2);
      expect(room['participantAvatarUrlsById'], <String, String>{
        'listener-1': 'https://example.test/listener.png',
        'user-2': 'https://example.test/user-2.png',
      });

      await service.leaveRoom(roomId: 'room-a', userId: 'user-2');

      room = (await roomRef.get()).data()!;
      expect(room['audienceUserIds'], <String>['listener-1']);
      expect(room['memberCount'], 1);
      expect(room['participantAvatarUrlsById'], <String, String>{
        'listener-1': 'https://example.test/listener.png',
      });
      expect(
        (await roomRef.collection('participants').doc('user-2').get()).exists,
        isFalse,
      );
      expect(
        (await roomRef.collection('members').doc('user-2').get()).exists,
        isFalse,
      );
    });

    test('test accounts join without changing public room counts', () async {
      final firestore = FakeFirebaseFirestore();
      final service = _service(firestore);
      final roomRef = firestore.collection('rooms').doc('room-test');
      await roomRef.set({
        'hostId': 'host-1',
        'ownerId': 'host-1',
        'isAdult': false,
        'isLocked': false,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['listener-1'],
        'participantAvatarUrlsById': <String, String>{},
        'memberCount': 1,
      });

      final result = await service.joinRoom(
        roomId: 'room-test',
        userId: 'test-user',
        displayName: 'mixvy-e2e-1791928615594-ea8f39-w0',
        isTestAccount: true,
      );

      expect(result.isSuccess, isTrue);
      final room = (await roomRef.get()).data()!;
      expect(room['audienceUserIds'], <String>['listener-1']);
      expect(room['memberCount'], 1);
      final participant =
          await roomRef.collection('participants').doc('test-user').get();
      expect(participant.data()?['isTestAccount'], isTrue);
      expect(room['participantAvatarUrlsById'], isEmpty);
    });

    test('multiple leaves preserve a normalized empty population', () async {
      final firestore = FakeFirebaseFirestore();
      final firstService = _service(firestore);
      final secondService = _service(firestore);
      final roomRef = firestore.collection('rooms').doc('room-a');

      await roomRef.set({
        'hostId': 'host-1',
        'ownerId': 'host-1',
        'isAdult': false,
        'isLocked': false,
        'stageUserIds': <String>[],
        'audienceUserIds': <String>['user-1', 'user-2'],
        'participantAvatarUrlsById': <String, String>{
          'user-1': 'https://example.test/user-1.png',
          'user-2': 'https://example.test/user-2.png',
        },
        'memberCount': 2,
      });
      for (final userId in const ['user-1', 'user-2']) {
        await roomRef.collection('participants').doc(userId).set({
          'userId': userId,
          'role': 'audience',
        });
        await roomRef.collection('members').doc(userId).set({
          'userId': userId,
          'role': 'member',
        });
      }

      await firstService.leaveRoom(roomId: 'room-a', userId: 'user-1');
      await secondService.leaveRoom(roomId: 'room-a', userId: 'user-2');

      final room = (await roomRef.get()).data()!;
      expect(room['audienceUserIds'], isEmpty);
      expect(room['stageUserIds'], isEmpty);
      expect(room['participantAvatarUrlsById'], isEmpty);
      expect(room['memberCount'], 0);
      expect((await roomRef.collection('participants').get()).docs, isEmpty);
      expect((await roomRef.collection('members').get()).docs, isEmpty);
    });

    test('host leave ends the room', () async {
      final firestore = FakeFirebaseFirestore();
      final service = _service(firestore);
      final roomRef = firestore.collection('rooms').doc('room-host');

      await roomRef.set({
        'hostId': 'host-1',
        'ownerId': 'host-1',
        'isLive': true,
        'stageUserIds': <String>['host-1'],
        'audienceUserIds': <String>[],
        'participantAvatarUrlsById': <String, String>{},
        'memberCount': 1,
      });
      await roomRef.collection('participants').doc('host-1').set({
        'userId': 'host-1',
        'role': 'host',
      });
      await roomRef.collection('members').doc('host-1').set({
        'userId': 'host-1',
        'role': 'owner',
      });

      await service.leaveRoom(roomId: 'room-host', userId: 'host-1');

      final room = (await roomRef.get()).data()!;
      expect(room['isLive'], isFalse);
      expect(room['endedAt'], isNotNull);
      expect(room['memberCount'], 0);
    });
  });
}
