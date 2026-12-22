import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Discover empty state provides a narrow-safe live rooms CTA', () {
    final source = File(
      'lib/features/social/screens/social_hub_screen.dart',
    ).readAsStringSync();

    expect(source, contains("'No real users are online yet."));
    expect(source, contains("'Browse Live Rooms'"));
    expect(source, contains('constraints.maxWidth < 520'));
    expect(source, contains("context.go('/rooms')"));
  });

  test('Discover cards include bio context when available', () {
    final source = File(
      'lib/features/social/screens/social_hub_screen.dart',
    ).readAsStringSync();

    expect(source, contains("(user.bio ?? '').trim().isNotEmpty"));
    expect(source, contains('user.bio!.trim()'));
    expect(source, contains("'Add friend'"));
  });
}
