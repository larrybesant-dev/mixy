import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/services/media_device_constraints.dart';

void main() {
  test('uses exact selected devices with non-exact full-HD video ideals', () {
    final constraints = buildPreferredMediaConstraints(
      video: true,
      audio: true,
      cameraDeviceId: 'camera-2',
      microphoneDeviceId: 'mic-3',
    );

    expect(constraints['audio'], {
      'deviceId': {'exact': 'mic-3'},
    });
    expect(constraints['video'], {
      'deviceId': {'exact': 'camera-2'},
      'width': {'ideal': 1920},
      'height': {'ideal': 1080},
      'frameRate': {'ideal': 30},
    });
  });

  test('keeps device access optional when no preference exists', () {
    final constraints = buildPreferredMediaConstraints(
      video: true,
      audio: false,
    );

    expect(constraints['audio'], isFalse);
    expect((constraints['video'] as Map<String, dynamic>), isNot(
      contains('deviceId'),
    ));
  });
}
