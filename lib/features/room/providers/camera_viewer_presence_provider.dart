import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../services/camera_viewer_tracker.dart';
import '../../../services/rtdb_camera_viewer_tracker.dart';

typedef CameraViewerPresenceKey = ({
  String roomId,
  String streamOwnerId,
});

final cameraViewerPresenceServiceProvider =
Provider.autoDispose<CameraViewerTracker>((ref) {
  final presenceService = ref.watch(rtdbPresenceServiceProvider);
  return RtdbCameraViewerTracker(
    ref.watch(firebaseDatabaseProvider),
    sessionId: presenceService.sessionId,
  );
});

final cameraViewerIdsProvider = StreamProvider.autoDispose
    .family<Set<String>, CameraViewerPresenceKey>((ref, key) {
  return ref
      .watch(cameraViewerPresenceServiceProvider)
      .watchViewerIds(
        roomId: key.roomId,
        streamOwnerId: key.streamOwnerId,
      );
});
