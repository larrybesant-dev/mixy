import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const cameraViewerPermissionFunctionRegion = 'us-central1';

abstract class CameraViewerPermissionService {
  Future<void> setViewerPermission({
    required String roomId,
    required String ownerUserId,
    required String viewerUserId,
    required bool approved,
  });
}

class CloudFunctionCameraViewerPermissionService
    implements CameraViewerPermissionService {
  CloudFunctionCameraViewerPermissionService(this._functions);

  final FirebaseFunctions _functions;

  @override
  Future<void> setViewerPermission({
    required String roomId,
    required String ownerUserId,
    required String viewerUserId,
    required bool approved,
  }) async {
    await _functions.httpsCallable('setCameraViewerPermission').call<void>({
      'roomId': roomId,
      'ownerUserId': ownerUserId,
      'viewerUserId': viewerUserId,
      'approved': approved,
    });
  }
}

final cameraViewerPermissionServiceProvider =
    Provider<CameraViewerPermissionService>((ref) {
  return CloudFunctionCameraViewerPermissionService(
    FirebaseFunctions.instanceFor(region: cameraViewerPermissionFunctionRegion),
  );
});
