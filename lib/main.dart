import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:mixvy/firebase_options.dart';
import 'observability/provider_observer.dart';
import 'observability/startup_timeline.dart';
import 'app/app.dart';
import 'app/boot_state.dart';
import 'app/boot_state_notifier.dart';
import 'core/logger.dart';
import 'core/telemetry/launch_monitoring.dart';
import 'core/telemetry/web_vitals.dart';
import 'dev/firebase_emulator_bootstrap.dart';
import 'services/diagnostic_logger.dart';

bool get _crashlyticsSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS);

// ignore: unused_element
const String _appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: 'dev-local',
);

Future<void> main() async {
  final startup = StartupProfiler.instance;
  startup.markAppStartTime();
  startup.markMainStart();

  WidgetsFlutterBinding.ensureInitialized();
  startup.markBindingReady();

  if (kIsWeb) {
    setUrlStrategy(PathUrlStrategy());
    // Exposes the semantics tree up front so accessible selectors work
    // without the manual "Enable accessibility" click.
    SemanticsBinding.instance.ensureSemantics();
  }

  var firebaseInitialized = false;
  Object? firebaseInitializationError;
  StackTrace? firebaseInitializationStackTrace;

  // Initialize Firebase native platform bindings cleanly BEFORE layout initialization
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await FirebaseEmulatorBootstrap.configure();
    debugPrint('[Firebase] Firebase initialized successfully');

    if (kIsWeb && !FirebaseEmulatorBootstrap.enabled) {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: 50 * 1024 * 1024,
        ignoreUndefinedProperties: true,
        webExperimentalForceLongPolling: false,
        webExperimentalAutoDetectLongPolling: true,
        host: 'firestore.googleapis.com',
        sslEnabled: true,
      );
      startWebVitalsMonitoring();
      debugPrint('[Firebase] Firestore web transport configured');
    }
    firebaseInitialized = true;
    startup.markFirebaseReady(success: true);

    // Setup production logging: Route [MIXVY_DEBUG] logs to Firebase Crashlytics
    // only on platforms where the plugin is available.
    if (!kDebugMode && _crashlyticsSupported) {
      DiagnosticLogger.setProductionHandler((log) {
        try {
          // Route all diagnostic logs to Crashlytics
          FirebaseCrashlytics.instance.recordError(
            log.message,
            StackTrace.current,
            reason: '${log.category} [${log.severity}]',
            printDetails: true,
            fatal: log.severity == 'CRIT', // Mark CRITICAL logs as fatal
          );

          // Also add to custom keys for dashboard filtering
          FirebaseCrashlytics.instance
              .setCustomKey('diagnostic_severity', log.severity);
          FirebaseCrashlytics.instance
              .setCustomKey('diagnostic_category', log.category);

          // Log structured metadata if present
          if (log.metadata != null && log.metadata!.isNotEmpty) {
            FirebaseCrashlytics.instance.setCustomKey(
              'diagnostic_metadata',
              log.metadata.toString(),
            );
          }
        } catch (_) {
          // Never let diagnostics transport failures impact runtime.
        }
      });
      debugPrint(
          '[Logging] Production handler configured for Firebase Crashlytics');
    } else {
      debugPrint(
        '[Logging] DiagnosticLogger will output to console '
        '(debug build or Crashlytics unsupported platform).',
      );
    }
  } catch (e, stackTrace) {
    firebaseInitializationError = e;
    firebaseInitializationStackTrace = stackTrace;
    startup.markFirebaseReady(
      success: false,
      error: e,
      stackTrace: stackTrace,
    );
    debugPrint('[Firebase] Firebase initialization failed: $e');
    Logger.error(
      'Firebase initialization failed',
      error: e,
      stackTrace: stackTrace,
    );
  }

  // App Check — Phase 1: instrumentation only, NOT enforced anywhere.
  // - No Firestore/Storage rule or Firebase Console enforcement change ships
  //   with this. Requests work identically whether or not a valid token is
  //   attached; this only lets the App Check console start reporting a
  //   verified-vs-unverified traffic ratio for future rollout decisions.
  // - Debug builds use the debug provider, which works without any console
  //   attestation registration. Release builds use Play Integrity (Android)
  //   and App Attest with DeviceCheck fallback (Apple). Web only activates
  //   if a reCAPTCHA site key is supplied via --dart-define=RECAPTCHA_SITE_KEY
  //   (left unset by default) so this can never fail on a stale/unregistered
  //   key in production.
  // - Wrapped in its own try/catch, separate from Firebase init, so a
  //   misconfigured or unregistered provider can NEVER block app startup or
  //   auth/Firestore access (fail-open). This avoids repeating the July 2026
  //   incident where App Check activation blocked real users from rooms.
  try {
    const recaptchaSiteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');
    const disableWebAppCheck = String.fromEnvironment(
      'DISABLE_WEB_APPCHECK',
      defaultValue: 'false',
    );
    final webAppCheckDisabled =
        disableWebAppCheck.toLowerCase().trim() == 'true';

    if (FirebaseEmulatorBootstrap.enabled) {
      debugPrint('[Firebase] App Check skipped for local emulators');
    } else if (kIsWeb && webAppCheckDisabled) {
      debugPrint(
        '[Firebase] App Check disabled on web via DISABLE_WEB_APPCHECK=true',
      );
    } else if (kIsWeb && recaptchaSiteKey.isEmpty) {
      debugPrint(
        '[Firebase] App Check skipped on web: no RECAPTCHA_SITE_KEY provided',
      );
    } else {
      await FirebaseAppCheck.instance.activate(
        providerWeb: recaptchaSiteKey.isEmpty
            ? null
            : ReCaptchaV3Provider(recaptchaSiteKey),
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleAppAttestWithDeviceCheckFallbackProvider(),
      );
      debugPrint('[Firebase] App Check activated (monitor-only, not enforced)');
    }
  } catch (e) {
    // Never let App Check activation failures block startup or requests.
    debugPrint('[Firebase] App Check activation failed (non-fatal): $e');
    Logger.warning(
      'App Check activation failed (non-fatal)',
      error: e,
    );

    if (kIsWeb) {
      debugPrint(
        '[Firebase] Web App Check troubleshooting: verify RECAPTCHA_SITE_KEY, '
        'authorized domain, and App Check web app registration. '
        'Use --dart-define=DISABLE_WEB_APPCHECK=true for temporary local bypass.',
      );
    }
  }

  startup.markBootstrapResolved(
    resolution: firebaseInitialized
        ? BootstrapResolution.ready
        : BootstrapResolution.degraded,
    detail: firebaseInitialized ? 'firebase=ready' : 'firebase=failed',
    error: firebaseInitializationError,
    stackTrace: firebaseInitializationStackTrace,
  );

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    LaunchMonitoring.record(
      action: LaunchMonitoring.uncaughtError,
      message: 'Unhandled Flutter framework error.',
      result: 'framework',
      metadata: buildUncaughtErrorMetadata(
        error: details.exception,
        stackTrace: details.stack,
        route: _currentLaunchRoute(),
        buildVersion: _appVersion,
      ),
      error: details.exception,
      stackTrace: details.stack,
    );
    Logger.error(
      'Unhandled Flutter framework error',
      error: details.exception,
      stackTrace: details.stack,
      fatal: true,
    );
  };

  ui.PlatformDispatcher.instance.onError = (error, stackTrace) {
    LaunchMonitoring.record(
      action: LaunchMonitoring.uncaughtError,
      message: 'Unhandled platform error.',
      result: 'platform',
      metadata: buildUncaughtErrorMetadata(
        error: error,
        stackTrace: stackTrace,
        route: _currentLaunchRoute(),
        buildVersion: _appVersion,
      ),
      error: error,
      stackTrace: stackTrace,
    );
    Logger.error(
      'Unhandled platform error',
      error: error,
      stackTrace: stackTrace,
      fatal: true,
    );
    return true;
  };

  WidgetsBinding.instance.addPostFrameCallback((_) {
    startup.markFirstFrameRendered();
  });

  runApp(
    ProviderScope(
      observers: [MixvyProviderObserver()],
      overrides: [
        bootStateProvider.overrideWith(
          (ref) => BootStateNotifier(initialState: BootState.loading),
        ),
      ],
      child: const MixVyApp(),
    ),
  );
}

String _currentLaunchRoute() {
  final route =
      kIsWeb ? Uri.base.path : ui.PlatformDispatcher.instance.defaultRouteName;
  return route.isEmpty ? '/' : route;
}
