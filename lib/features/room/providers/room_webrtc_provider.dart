import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/agora_constants.dart';
import '../../../services/rtc_room_service.dart';
import '../../../services/connection_recovery_handler.dart';
import '../../../core/telemetry/launch_monitoring.dart';
import '../controllers/webrtc_controller.dart';
import '../room_controller.dart';
import '../room_permissions.dart';
import '../repository/room_repository.dart';
import '../../auth/controllers/auth_controller.dart';
import 'connection_recovery_provider.dart';

/// Represents the state of WebRTC for a single room
class RoomWebRTCState {
  final String roomId;
  final String userId;
  final bool isConnected;
  final List<int> remoteUserUids;
  final bool isLocalVideoCapturing;
  final bool isLocalAudioMuted;
  final RtcConnectionState connectionState;
  final int reconnectAttemptCount;
  final RtcRoomService? service;
  final String? error;

  RoomWebRTCState({
    required this.roomId,
    required this.userId,
    this.isConnected = false,
    this.remoteUserUids = const [],
    this.isLocalVideoCapturing = false,
    this.isLocalAudioMuted = true,
    this.connectionState = RtcConnectionState.idle,
    this.reconnectAttemptCount = 0,
    this.service,
    this.error,
  });

  RoomWebRTCState copyWith({
    String? roomId,
    String? userId,
    bool? isConnected,
    List<int>? remoteUserUids,
    bool? isLocalVideoCapturing,
    bool? isLocalAudioMuted,
    RtcConnectionState? connectionState,
    int? reconnectAttemptCount,
    RtcRoomService? service,
    String? error,
  }) {
    return RoomWebRTCState(
      roomId: roomId ?? this.roomId,
      userId: userId ?? this.userId,
      isConnected: isConnected ?? this.isConnected,
      remoteUserUids: remoteUserUids ?? this.remoteUserUids,
      isLocalVideoCapturing:
          isLocalVideoCapturing ?? this.isLocalVideoCapturing,
      isLocalAudioMuted: isLocalAudioMuted ?? this.isLocalAudioMuted,
      connectionState: connectionState ?? this.connectionState,
      reconnectAttemptCount:
          reconnectAttemptCount ?? this.reconnectAttemptCount,
      service: service ?? this.service,
      error: error ?? this.error,
    );
  }
}

/// Family-based provider: Creates and manages WebRTC service for a specific room
/// Usage: ref.watch(roomWebRTCProvider(roomId))
final roomWebRTCProvider =
    FutureProvider.family<RoomWebRTCState, String>((ref, roomId) async {
  final authState = ref.watch(authControllerProvider);
  final webrtcController = ref.watch(webrtcControllerProvider);

  final userId = authState.uid ?? 'anonymous';

  try {
    // Create transport layer (WebRTC service) for this room
    final transport = await webrtcController.createTransport(userId: userId);

    return RoomWebRTCState(
      roomId: roomId,
      userId: userId,
      service: transport,
      isConnected: false,
    );
  } catch (e) {
    return RoomWebRTCState(
      roomId: roomId,
      userId: userId,
      error: e.toString(),
    );
  }
});

/// StateNotifier for managing active room WebRTC session
class RoomWebRTCNotifier extends StateNotifier<RoomWebRTCState?> {
  final Ref ref;
  final String roomId;
  late final Future<void> _initialization;

  RoomWebRTCNotifier(this.ref, this.roomId) : super(null) {
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    final webrtcData = await ref.read(roomWebRTCProvider(roomId).future);
    if (webrtcData.error == null && webrtcData.service != null) {
      state = webrtcData;

      // Set up callbacks
      _setupCallbacks(webrtcData.service!);

      // Initialize production networking (fetch TURN credentials)
      // Note: WebRtcRoomService initializes TURN credentials internally
    } else {
      state = webrtcData;
    }
  }

  void _setupCallbacks(RtcRoomService service) {
    service.onLocalVideoCaptureChanged = () {
      state =
          state?.copyWith(isLocalVideoCapturing: service.isLocalVideoCapturing);
    };

    service.onRemoteUserJoined = () {
      state = state?.copyWith(remoteUserUids: service.remoteUids);
    };

    service.onRemoteUserLeft = () {
      state = state?.copyWith(remoteUserUids: service.remoteUids);
    };

    /// When connection is lost, trigger automatic recovery via the recovery handler
    service.onConnectionLost = () {
      state = state?.copyWith(isConnected: false);

      // Trigger recovery handler with reconnection logic
      final recoveryNotifier =
          ref.read(connectionRecoveryProvider(roomId).notifier);

      // Define what "reconnect" means: attempt to re-establish the connection
      // by calling joinRoom again on the service
      Future<void> reconnectAction() async {
        if (state?.service == null) {
          throw Exception('Service not available for reconnection');
        }

        final svc = state!.service!;
        // Re-join the channel to re-establish signaling and peer connections
        // Note: joinRoom is idempotent - calling it again will restart the connection
        await _joinService(
          svc,
          publishCameraTrackOnJoin: service.isLocalVideoCapturing,
          publishMicrophoneTrackOnJoin: !service.isLocalAudioMuted,
        );
      }

      recoveryNotifier
          .beginRecovery(
            onReconnect: reconnectAction,
            errorMessage: 'Connection lost. Attempting recovery...',
          )
          .ignore(); // Fire and forget; recovery runs in background
    };

    /// Wire connection recovery state changes so UI can observe recovery progress
    service.onConnectionStateChanged = (newState) {
      state = state?.copyWith(
        connectionState: newState,
        reconnectAttemptCount: service.reconnectAttemptCount,
        // Auto-transition isConnected based on final state
        isConnected: newState == RtcConnectionState.connected,
      );
      if (newState == RtcConnectionState.failed) {
        LaunchMonitoring.record(
          action: LaunchMonitoring.rtcRecoveryExhausted,
          message: 'RTC recovery attempts were exhausted.',
          roomId: roomId,
          userId: state?.userId,
          result: 'failed',
          metadata: <String, Object?>{
            'attempt_count': service.reconnectAttemptCount,
          },
        );
      }
    };
  }

  int _stableUidFromUserId(String userId) {
    var uid = 0;
    for (final c in userId.codeUnits) {
      uid = (uid * 31 + c) & 0x7FFFFFFF;
    }
    if (uid == 0) uid = 1;
    return uid;
  }

  Future<void> _joinService(
    RtcRoomService service, {
    required bool publishCameraTrackOnJoin,
    required bool publishMicrophoneTrackOnJoin,
  }) async {
    final uid = _stableUidFromUserId(state!.userId);
    var token = '';
    if (!kIsWeb) {
      final credentials =
          await ref.read(roomRepositoryProvider).fetchAgoraToken(
                channelName: roomId,
                rtcUid: uid,
                fallbackAppId: AgoraConstants.appId,
              );
      await service.initialize(credentials.appId);
      token = credentials.token;
    }
    await service.joinRoom(
      token,
      roomId,
      uid,
      publishCameraTrackOnJoin: publishCameraTrackOnJoin,
      publishMicrophoneTrackOnJoin: publishMicrophoneTrackOnJoin,
    );
  }

  Future<void> _ensureJoinedChannel() async {
    if (state?.service == null) return;
    final service = state!.service!;
    if (service.isJoinedChannel) {
      if (state?.isConnected != true) {
        state = state?.copyWith(isConnected: true);
      }
      return;
    }

    await _joinService(
      service,
      publishCameraTrackOnJoin: false,
      publishMicrophoneTrackOnJoin: false,
    );

    state = state?.copyWith(
      isConnected: true,
      connectionState: service.connectionState,
      reconnectAttemptCount: service.reconnectAttemptCount,
      remoteUserUids: service.remoteUids,
      isLocalVideoCapturing: service.isLocalVideoCapturing,
      isLocalAudioMuted: service.isLocalAudioMuted,
    );
  }

  Future<void> joinAsAudience() async {
    try {
      await _initialization;
      final service = state?.service;
      if (service == null) {
        throw StateError(
          state?.error ?? 'RTC service is unavailable for room $roomId.',
        );
      }
      await _ensureJoinedChannel();
      state = state?.copyWith(
        isConnected: true,
        isLocalVideoCapturing: service.isLocalVideoCapturing,
        isLocalAudioMuted: service.isLocalAudioMuted,
      );
    } catch (e) {
      state = state?.copyWith(error: 'Failed to join: $e');
      rethrow;
    }
  }

  Future<void> toggleVideo(bool enabled) async {
    if (state?.service == null) return;

    try {
      await _ensureJoinedChannel();
      final service = state!.service!;
      final canBroadcastAudio = RoomPermissions.canBroadcastAudio(
        userId: state!.userId,
        speakerIds: ref.read(roomControllerProvider(roomId)).speakerIds,
      );
      await service.enableVideo(
        enabled,
        publishMicrophoneTrack: canBroadcastAudio && !service.isLocalAudioMuted,
      );
      state = state?.copyWith(
        isConnected: true,
        isLocalVideoCapturing: service.isLocalVideoCapturing,
        connectionState: service.connectionState,
      );
    } catch (e) {
      state = state?.copyWith(error: 'Failed to toggle video: $e');
      rethrow;
    }
  }

  Future<void> switchCamera() async {
    final service = state?.service;
    if (service == null || !service.supportsCameraSwitch) {
      throw UnsupportedError('Camera switching is not available');
    }
    await service.switchCamera();
  }

  Future<void> toggleAudio(
    bool enabled, {
    bool micClaimConfirmed = false,
  }) async {
    if (state?.service == null) return;

    try {
      if (enabled &&
          !micClaimConfirmed &&
          !RoomPermissions.canBroadcastAudio(
            userId: state!.userId,
            speakerIds: ref.read(roomControllerProvider(roomId)).speakerIds,
          )) {
        throw StateError(
          'Only the mic holder and invited speakers can broadcast audio.',
        );
      }
      await _ensureJoinedChannel();
      final service = state!.service!;
      await service.syncAudio(
        enabled ? RoomAudioState.speaking : RoomAudioState.muted,
      );
      state = state?.copyWith(
        isConnected: true,
        isLocalAudioMuted: service.isLocalAudioMuted,
        connectionState: service.connectionState,
      );
    } catch (e) {
      state = state?.copyWith(error: 'Failed to toggle audio: $e');
      rethrow;
    }
  }

  Future<void> toggleSystemAudioSharing(bool enabled) async {
    if (state?.service == null) return;

    try {
      final service = state!.service!;
      if (!service.supportsSystemAudioSharing) {
        throw UnsupportedError(
          'System audio sharing is available in the web app only.',
        );
      }
      if (enabled &&
          !RoomPermissions.canShareAudio(
            userId: state!.userId,
            speakerIds: ref.read(roomControllerProvider(roomId)).speakerIds,
            isMicEnabled: !service.isLocalAudioMuted,
          )) {
        throw StateError(
          'Turn on an authorized microphone before sharing audio.',
        );
      }

      await service.shareSystemAudio(enabled);
      // No state change needed - the UI watches isSharingSystemAudio on the service
    } catch (e) {
      state = state?.copyWith(error: 'Failed to toggle system audio: $e');
      rethrow;
    }
  }

  Future<void> setMicOutputVolume(double volume) async {
    await state?.service?.setMicVolume(volume);
  }

  Future<void> setSharedAudioOutputVolume(double volume) async {
    await state?.service?.setSharedAudioVolume(volume);
  }

  Future<void> setRoomOutputMuted(bool muted) async {
    final service = state?.service;
    if (service == null) {
      throw StateError('Room audio is not connected.');
    }
    await service.setSpeakerVolume(muted ? 0.0 : 1.0);
  }

  Future<void> disconnect() async {
    if (state?.service == null) return;

    try {
      await state!.service!.dispose();
      state = null;
    } catch (e) {
      state = state?.copyWith(error: 'Failed to disconnect: $e');
    }
  }
}

/// StateNotifier provider for managing active WebRTC session
final activeRoomWebRTCProvider =
    StateNotifierProvider.family<RoomWebRTCNotifier, RoomWebRTCState?, String>(
        (ref, roomId) {
  return RoomWebRTCNotifier(ref, roomId);
});
