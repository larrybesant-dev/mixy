import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wallet and referrals remain accessible while payments are disabled', () {
    final router = File('lib/router/app_router.dart').readAsStringSync();
    final settings =
        File('lib/presentation/screens/settings_screen.dart').readAsStringSync();

    expect(router, contains('AppRouteSegments.profileWallet'));
    expect(router, contains('AppRouteSegments.profileReferrals'));
    expect(settings, contains("context.go('/profile/wallet')"));
    expect(settings, contains("context.go('/profile/referrals')"));
    expect(
      settings.indexOf("context.go('/profile/wallet')"),
      lessThan(settings.indexOf('if (kPaymentsEnabled)')),
    );
  });

  test('Social discovery loading is bounded and retryable', () {
    final source = File(
      'lib/features/social/screens/social_circle_screen.dart',
    ).readAsStringSync();

    expect(source, contains('AppBoundedLoadingView'));
    expect(source, contains("fallbackContext: 'Social discovery'"));
    expect(source, contains('ref.invalidate(newMembersStreamProvider)'));
    expect(source, contains("'Social discovery is unavailable.'"));
  });
}
