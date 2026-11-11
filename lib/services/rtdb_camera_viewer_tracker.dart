import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import 'camera_viewer_tracker.dart';

@visibleForTesting
Set<String> parseCameraViewerIds(Object? value) {
  if (value is! Map) return const <String>{};

  return {
    for (final entry in value.entries)
      if (entry.key is String &&
          entry.value is Map &&
          (entry.value as Map).isNotEmpty)
        entry.key as String,
  };
}

class RtdbCameraViewerTracker implements CameraViewerTracker {
  RtdbCameraViewerTracker(this._rtdb, {required String sessionId})
    : _sessionId = sessionId;

  final FirebaseDatabase? _rtdb;
  final String _sessionId;

  Future<void> _mutationQueue = Future<void>.value();
  String? _activeRoomId;
  String? _activeViewerId;
  Set<CameraViewTarget> _activeTargets = const <CameraViewTarget>{};

  @override
  Future<void> setActiveViews({
    required String roomId,
    required String viewerId,
    required Set<CameraViewTarget> targets,
  }) {
    final normalizedRoomId = roomId.trim();
    final normalizedViewerId = viewerId.trim();
    if (normalizedRoomId.isEmpty || normalizedViewerId.isEmpty) {
      return Future<void>.error(
        ArgumentError('roomId and viewerId must not be empty'),
      );
    }

    final normalizedTargets = {
      for (final target in targets)
        if (target.streamOwnerId.trim().isNotEmpty &&
            target.streamId.trim().isNotEmpty &&
            target.streamOwnerId.trim() != normalizedViewerId)
          CameraViewTarget(
            streamOwnerId: target.streamOwnerId.trim(),
            streamId: target.streamId.trim(),
          ),
    };

    return _enqueue(() async {
      if (_rtdb == null) return;
      if (_activeRoomId != null &&
          (_activeRoomId != normalizedRoomId ||
              _activeViewerId != normalizedViewerId)) {
        await _removeTargets(
          roomId: _activeRoomId!,
          viewerId: _activeViewerId!,
          targets: _activeTargets,
        );
        _activeTargets = const <CameraViewTarget>{};
      }

      final removed = _activeTargets.difference(normalizedTargets);
      final added = normalizedTargets.difference(_activeTargets);
      await _removeTargets(
        roomId: normalizedRoomId,
        viewerId: normalizedViewerId,
        targets: removed,
      );
      await Future.wait(
        added.map(
          (target) => _registerTarget(
            roomId: normalizedRoomId,
            viewerId: normalizedViewerId,
            target: target,
          ),
        ),
      );

      _activeRoomId = normalizedRoomId;
      _activeViewerId = normalizedViewerId;
      _activeTargets = Set.unmodifiable(normalizedTargets);
    });
  }

  @override
  Future<void> clearActiveViews({
    required String roomId,
    required String viewerId,
  }) {
    final normalizedRoomId = roomId.trim();
    final normalizedViewerId = viewerId.trim();
    if (normalizedRoomId.isEmpty || normalizedViewerId.isEmpty) {
      return Future<void>.error(
        ArgumentError('roomId and viewerId must not be empty'),
      );
    }

    return _enqueue(() async {
      if (_rtdb == null ||
          _activeRoomId != normalizedRoomId ||
          _activeViewerId != normalizedViewerId) {
        return;
      }
      await _removeTargets(
        roomId: normalizedRoomId,
        viewerId: normalizedViewerId,
        targets: _activeTargets,
      );
      _activeRoomId = null;
      _activeViewerId = null;
      _activeTargets = const <CameraViewTarget>{};
    });
  }

  @override
  Stream<Set<String>> watchViewerIds({
    required String roomId,
    required String streamOwnerId,
  }) {
    final normalizedRoomId = roomId.trim();
    final normalizedOwnerId = streamOwnerId.trim();
    if (_rtdb == null ||
        normalizedRoomId.isEmpty ||
        normalizedOwnerId.isEmpty) {
      return Stream.value(const <String>{});
    }

    return _rtdb
        .ref('camera_viewers/$normalizedRoomId/$normalizedOwnerId')
        .onValue
        .map((event) => parseCameraViewerIds(event.snapshot.value))
        .handleError((Object error, StackTrace stackTrace) {
      debugPrint(
        '[RTDB] camera viewer watch failed: $error\n$stackTrace',
      );
      return const <String>{};
    });
  }

  DatabaseReference _targetRef({
    required String roomId,
    required String viewerId,
    required CameraViewTarget target,
  }) {
    return _rtdb!.ref(
      'camera_viewers/$roomId/${target.streamOwnerId}/$viewerId/$_sessionId',
    );
  }

  Future<void> _registerTarget({
    required String roomId,
    required String viewerId,
    required CameraViewTarget target,
  }) async {
    final ref = _targetRef(
      roomId: roomId,
      viewerId: viewerId,
      target: target,
    );
    await ref.onDisconnect().remove();
    await ref.set({
      'viewer_id': viewerId,
      'stream_owner_id': target.streamOwnerId,
      'stream_id': target.streamId,
      'started_at': ServerValue.timestamp,
    });
  }

  Future<void> _removeTargets({
    required String roomId,
    required String viewerId,
    required Set<CameraViewTarget> targets,
  }) async {
    await Future.wait(
      targets.map((target) async {
        final ref = _targetRef(
          roomId: roomId,
          viewerId: viewerId,
          target: target,
        );
        await ref.onDisconnect().cancel();
        await ref.remove();
      }),
    );
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    _mutationQueue = _mutationQueue.then((_) => operation()).catchError(
      (Object error, StackTrace stackTrace) {
        debugPrint(
          '[RTDB] camera viewer presence update failed: $error\n$stackTrace',
        );
      },
    );
    return _mutationQueue;
  }
}
