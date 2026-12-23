import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/services/camera_viewer_permission_service.dart';

void main() {
  test('camera permission callable targets its deployed region', () {
    expect(cameraViewerPermissionFunctionRegion, 'us-central1');

    final source = File(
      'lib/services/camera_viewer_permission_service.dart',
    ).readAsStringSync();
    expect(
      source,
      contains(
        'FirebaseFunctions.instanceFor('
        'region: cameraViewerPermissionFunctionRegion)',
      ),
    );
    expect(source, isNot(contains("instanceFor(region: 'us-east1')")));
  });
}
