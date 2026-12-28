import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/feed/providers/user_providers.dart';

void main() {
  test('public profile username uses only public identity fields', () {
    expect(
      publicUsernameFromProfileData({
        'username': 'Public Name',
        'displayName': 'Legacy Name',
        'email': 'private@example.test',
        'coinBalance': 5000,
      }),
      'Public Name',
    );
    expect(
      publicUsernameFromProfileData({
        'username': ' ',
        'displayName': 'Legacy Name',
        'email': 'private@example.test',
      }),
      'Legacy Name',
    );
    expect(
      publicUsernameFromProfileData({
        'email': 'private@example.test',
        'coinBalance': 5000,
      }),
      isNull,
    );
  });

  test('Flutter identity UI does not watch RTDB user displayName paths', () {
    for (final path in [
      'lib/core/providers/firebase_providers.dart',
      'lib/presentation/providers/user_provider.dart',
      'lib/features/feed/widgets/live_room_card.dart',
      'lib/features/room/presentation/live_room_screen.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, isNot(contains('displayNameLiveProvider')), reason: path);
      expect(
        source,
        isNot(contains("users/\$normalizedUserId/displayName")),
        reason: path,
      );
    }
  });
}
