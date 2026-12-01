class CameraViewTarget {
  const CameraViewTarget({
    required this.streamOwnerId,
    required this.streamId,
  });

  final String streamOwnerId;
  final String streamId;

  @override
  bool operator ==(Object other) {
    return other is CameraViewTarget &&
        other.streamOwnerId == streamOwnerId &&
        other.streamId == streamId;
  }

  @override
  int get hashCode => Object.hash(streamOwnerId, streamId);
}

abstract class CameraViewerTracker {
  Future<void> setActiveViews({
    required String roomId,
    required String viewerId,
    required Set<CameraViewTarget> targets,
  });

  Future<void> clearActiveViews({
    required String roomId,
    required String viewerId,
  });

  Stream<Set<String>> watchViewerIds({
    required String roomId,
    required String streamOwnerId,
  });
}
