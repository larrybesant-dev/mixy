import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/room/models/room_gift_event.dart';

void main() {
  group('RoomGiftEvent makeItRainOnCam', () {
    test('reads an enabled camera effect', () {
      final event = RoomGiftEvent.fromJson('gift-1', {
        'receiverId': 'receiver-1',
        'makeItRainOnCam': true,
      });

      expect(event.makeItRainOnCam, isTrue);
    });

    test('defaults to disabled for legacy and invalid values', () {
      final missing = RoomGiftEvent.fromJson('gift-1', {});
      final invalid = RoomGiftEvent.fromJson('gift-2', {
        'makeItRainOnCam': 'true',
      });

      expect(missing.makeItRainOnCam, isFalse);
      expect(invalid.makeItRainOnCam, isFalse);
    });
  });
}
