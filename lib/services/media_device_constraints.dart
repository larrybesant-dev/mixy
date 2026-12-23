Map<String, dynamic> buildPreferredMediaConstraints({
  required bool video,
  required bool audio,
  String? cameraDeviceId,
  String? microphoneDeviceId,
}) {
  final normalizedCameraId = cameraDeviceId?.trim() ?? '';
  final normalizedMicrophoneId = microphoneDeviceId?.trim() ?? '';

  return {
    'audio': !audio
        ? false
        : normalizedMicrophoneId.isEmpty
            ? true
            : {
                'deviceId': {'exact': normalizedMicrophoneId},
              },
    'video': !video
        ? false
        : {
            if (normalizedCameraId.isNotEmpty)
              'deviceId': {'exact': normalizedCameraId},
            'width': {'ideal': 1920},
            'height': {'ideal': 1080},
            'frameRate': {'ideal': 30},
          },
  };
}
