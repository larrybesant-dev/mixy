import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mixvy/router/app_router.dart';
import 'package:mixvy/router/route_state_bridge.dart';
import 'package:mixvy/features/payments/payment_provider.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'package:mixvy/services/presence_controller.dart';
import '../core/theme.dart';
import 'boot_state.dart';
import 'boot_state_notifier.dart';

class MixVyApp extends ConsumerWidget {
  const MixVyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootState = ref.watch(bootStateProvider);
    final authState = ref.watch(authControllerProvider);
    ref.watch(presenceControllerProvider);

    // This is a no-op while the payments feature flag is disabled.
    ref.watch(stripeInitializationProvider);

    if (kDebugMode) {
      debugPrint(
          '[MixVyApp] bootState=$bootState, authState.isRoutingStable=${authState.isRoutingStable}, authState.phase=${authState.phase}');
    }

    // Automatically transition to ready state once auth is stable
    if (bootState == BootState.loading && authState.isRoutingStable) {
      if (kDebugMode) {
        debugPrint('[MixVyApp] Auth is stable, calling setReady()');
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(bootStateProvider.notifier).setReady();
      });
    }

    // While loading, show the loading container
    if (bootState == BootState.loading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: midnightCreativeTheme,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            backgroundColor: Color(0xFF0A0A0E),
            body: Center(
              child: CircularProgressIndicator(color: Colors.purple),
            ),
          ),
        ),
      );
    }

    // Keep router instance stable (cached, not recreated on rebuild).
    // State changes are driven by refreshListenable in routerProvider,
    // which watches auth/user changes without recreating the router itself.
    final router = ref.read(routerProvider);
    ref.watch(routeStateBridgeProvider(router));

    return MaterialApp.router(
      title: 'MixVy',
      debugShowCheckedModeBanner: false,
      theme: midnightCreativeTheme,
      routerConfig: router,
    );
  }
}
