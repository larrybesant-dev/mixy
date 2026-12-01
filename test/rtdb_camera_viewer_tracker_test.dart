import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/services/camera_viewer_tracker.dart';
import 'package:mixvy/services/rtdb_camera_viewer_tracker.dart';

void main() {
  test('camera view targets compare by owner and stream', () {
    expect(
      const CameraViewTarget(
        streamOwnerId: 'owner-a',
        streamId: 'remote_42',
      ),
      const CameraViewTarget(
        streamOwnerId: 'owner-a',
        streamId: 'remote_42',
      ),
    );
  });

  test('viewer parser includes users with at least one active session', () {
    expect(
      parseCameraViewerIds({
        'viewer-a': {
          'session-a': {
            'stream_id': 'remote_42',
          },
        },
        'viewer-b': <String, Object?>{},
        'viewer-c': 'invalid',
      }),
      {'viewer-a'},
    );
  });

  test('viewer parser rejects non-map snapshots', () {
    expect(parseCameraViewerIds(null), isEmpty);
    expect(parseCameraViewerIds('invalid'), isEmpty);
  });

  test('tracker requires the canonical RTDB presence session id', () async {
    final tracker = RtdbCameraViewerTracker(null, sessionId: 'session-a');

    await expectLater(
      tracker.watchViewerIds(
        roomId: 'room-a',
        streamOwnerId: 'owner-a',
      ),
      emits(isEmpty),
    );
  });
}
