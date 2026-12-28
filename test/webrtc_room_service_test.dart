import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:mixvy/services/webrtc_room_service.dart';
import 'package:mixvy/core/streams/stream_lifecycle_manager.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class MockRTCPeerConnection extends Mock implements RTCPeerConnection {}

class MockMediaStream extends Mock implements MediaStream {}

class MockMediaStreamTrack extends Mock implements MediaStreamTrack {}

class MockStreamLifecycleManager extends Mock
    implements StreamLifecycleManager {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WebRtcRoomService service;
  late FakeFirebaseFirestore firestore;
  late MockStreamLifecycleManager lifecycleManager;

  setUpAll(() {
    registerFallbackValue(RTCSessionDescription('', 'offer'));
  });

  setUp(() {
    firestore = FakeFirebaseFirestore();
    lifecycleManager = MockStreamLifecycleManager();
    service = WebRtcRoomService(
      firestore: firestore,
      localUserId: 'test-user',
      streamLifecycleManager: lifecycleManager,
    );
  });

  group('WebRtcRoomService', () {
    test('resolves simultaneous offer glare with deterministic peer roles',
        () async {
      final politePeerConnection = MockRTCPeerConnection();
      final impolitePeerConnection = MockRTCPeerConnection();
      when(() => politePeerConnection.signalingState).thenReturn(
        RTCSignalingState.RTCSignalingStateHaveLocalOffer,
      );
      when(() => impolitePeerConnection.signalingState).thenReturn(
        RTCSignalingState.RTCSignalingStateHaveLocalOffer,
      );
      when(() => politePeerConnection.setLocalDescription(any()))
          .thenAnswer((_) async {});

      final politeResolution = await resolveOfferCollision(
        peerConnection: politePeerConnection,
        localUserId: 'alice',
        remotePeerId: 'debo',
      );
      final impoliteResolution = await resolveOfferCollision(
        peerConnection: impolitePeerConnection,
        localUserId: 'debo',
        remotePeerId: 'alice',
      );

      expect(politeResolution, OfferCollisionResolution.rolledBack);
      final rollback = verify(
        () => politePeerConnection.setLocalDescription(captureAny()),
      ).captured.single as RTCSessionDescription;
      expect(rollback.type, 'rollback');
      expect(rollback.sdp, isNull);

      expect(impoliteResolution, OfferCollisionResolution.ignored);
      verifyNever(() => impolitePeerConnection.setLocalDescription(any()));
    });

    test('only treats active unmuted video tracks as renderable', () {
      final stream = MockMediaStream();
      final track = MockMediaStreamTrack();
      when(() => stream.getVideoTracks()).thenReturn([track]);
      when(() => track.enabled).thenReturn(true);
      when(() => track.muted).thenReturn(false);

      expect(hasRenderableVideoTrack(stream), isTrue);

      when(() => track.muted).thenReturn(true);
      expect(hasRenderableVideoTrack(stream), isFalse);

      when(() => track.muted).thenReturn(false);
      when(() => track.enabled).thenReturn(false);
      expect(hasRenderableVideoTrack(stream), isFalse);
    });

    test('initializes with firestore', () {
      expect(service, isNotNull);
      expect(service.supportsSystemAudioSharing, isTrue);
    });

    test('exposes STUN-only warning state when TURN retrieval fails', () async {
      final fallbackService = WebRtcRoomService(
        firestore: firestore,
        localUserId: 'test-user',
        streamLifecycleManager: lifecycleManager,
        turnIceServerLoader: () async => throw StateError('TURN unavailable'),
      );

      await fallbackService.initializeProductionNetworking();

      expect(fallbackService.isTurnFallbackActive, isTrue);
      expect(fallbackService.connectionWarning, contains('TURN relay'));
    });

    test('can mute and restore incoming room playback', () async {
      await expectLater(service.setSpeakerVolume(0.0), completes);
      await expectLater(service.setSpeakerVolume(1.0), completes);
    });

    test('registers a browser connection identity when joining', () async {
      await service.joinRoom('', 'room-a', 42);

      final participant = await firestore
          .collection('webrtc_sessions')
          .doc('room-a')
          .collection('participants')
          .doc('test-user')
          .get();

      expect(participant.data()?['connectionId'], isA<String>());
      expect(
        (participant.data()?['connectionId'] as String?)?.isNotEmpty,
        isTrue,
      );

      await service.dispose();

      final session =
          await firestore.collection('webrtc_sessions').doc('room-a').get();
      expect(session.data()?['active'], isFalse);
    });

    test(
        'ensureDeviceAccess throws in unit environment without plugin bindings',
        () async {
      await expectLater(
        service.ensureDeviceAccess(video: true, audio: true),
        throwsA(isA<Exception>()),
      );
    });

    // Note: Testing createRoom/joinRoom requires mocking global methods
    // like createPeerConnection, which is difficult in pure unit tests
    // without dependency injection for the factory.
  });
}
