import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import 'app_telemetry.dart';

const int _maxErrorTypeLength = 80;
const int _maxErrorMessageLength = 240;
const int _maxRouteLength = 160;
const int _maxBuildVersionLength = 80;
const int _maxStackFrameLength = 240;
const int _maxStackFrames = 2;

final RegExp _emailPattern = RegExp(
  r'\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b',
  caseSensitive: false,
);
final RegExp _urlPattern = RegExp(r'https?://[^\s)]+', caseSensitive: false);
final RegExp _windowsUserPathPattern = RegExp(
  r'[A-Z]:[\\/]+Users[\\/]+[^\\/\s:]+',
  caseSensitive: false,
);
final RegExp _unixUserPathPattern = RegExp(
  r'/(?:Users|home)/[^/\s:]+',
  caseSensitive: false,
);
final RegExp _tokenPattern = RegExp(r'\b[A-Za-z0-9_-]{32,}\b');

Map<String, Object> buildUncaughtErrorMetadata({
  required Object error,
  required StackTrace? stackTrace,
  required String route,
  required String buildVersion,
}) {
  final parsedRoute = Uri.tryParse(route);
  final routePath =
      parsedRoute?.path.isNotEmpty == true ? parsedRoute!.path : '/';
  final stackFrames = (stackTrace?.toString().split('\n') ?? const <String>[])
      .map((frame) => frame.trim())
      .where((frame) => frame.isNotEmpty)
      .take(_maxStackFrames)
      .map((frame) => _sanitizeTelemetryText(frame, _maxStackFrameLength))
      .toList(growable: false);

  return <String, Object>{
    'errorType': _sanitizeTelemetryText(
      error.runtimeType.toString(),
      _maxErrorTypeLength,
    ),
    'errorMessage': _sanitizeTelemetryText(
      error.toString(),
      _maxErrorMessageLength,
    ),
    'route': _sanitizeTelemetryText(routePath, _maxRouteLength),
    'buildVersion': _sanitizeTelemetryText(
      buildVersion,
      _maxBuildVersionLength,
    ),
    'stackFrames': stackFrames,
  };
}

String _sanitizeTelemetryText(String value, int maxLength) {
  final sanitized = value
      .replaceAll(_emailPattern, '[redacted-email]')
      .replaceAll(_urlPattern, '[redacted-url]')
      .replaceAll(_windowsUserPathPattern, r'C:\Users\[redacted]')
      .replaceAll(_unixUserPathPattern, '/home/[redacted]')
      .replaceAll(_tokenPattern, '[redacted-token]')
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .trim();
  return sanitized.length <= maxLength
      ? sanitized
      : sanitized.substring(0, maxLength);
}

class LaunchMonitoring {
  LaunchMonitoring._();

  static const authFailure = 'launch_auth_failure';
  static const staleRoomNavigation = 'launch_stale_room_navigation';
  static const messagingFreshness = 'launch_messaging_freshness';
  static const rtcRecoveryExhausted = 'launch_rtc_recovery_exhausted';
  static const paymentEntitlementMismatch =
      'launch_payment_entitlement_mismatch';
  static const uncaughtError = 'launch_uncaught_error';

  static const messageAckWarning = Duration(seconds: 5);

  static void record({
    required String action,
    required String message,
    String level = 'error',
    String? userId,
    String? roomId,
    String? result,
    Map<String, Object?> metadata = const <String, Object?>{},
    Object? error,
    StackTrace? stackTrace,
  }) {
    AppTelemetry.logAction(
      level: level,
      domain: 'ops',
      action: action,
      message: message,
      userId: userId,
      roomId: roomId,
      result: result,
      metadata: metadata,
      error: error,
      stackTrace: stackTrace,
    );
    unawaited(_forward(action: action, result: result, metadata: metadata));
  }

  static Future<void> _forward({
    required String action,
    String? result,
    required Map<String, Object?> metadata,
  }) async {
    try {
      await FirebaseFunctions.instance
          .httpsCallable('recordOperationalSignal')
          .call<void>(<String, Object?>{
        'code': action,
        if (result != null) 'result': result,
        'metadata': metadata,
      });
    } catch (_) {
      // Monitoring transport must never affect the user flow it observes.
    }
  }
}
