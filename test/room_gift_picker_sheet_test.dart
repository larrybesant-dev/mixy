import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/widgets/room_gift_picker_sheet.dart';

void main() {
  group('canSendRoomGift', () {
    test('allows a free gift without coins', () {
      expect(
        canSendRoomGift(
          freeGiftsRemaining: 1,
          coinBalance: 0,
          coinCost: 100,
        ),
        isTrue,
      );
    });

    test('allows a coin-funded gift after free gifts are exhausted', () {
      expect(
        canSendRoomGift(
          freeGiftsRemaining: 0,
          coinBalance: 100,
          coinCost: 100,
        ),
        isTrue,
      );
    });

    test('rejects a gift when both funding paths are insufficient', () {
      expect(
        canSendRoomGift(
          freeGiftsRemaining: 0,
          coinBalance: 99,
          coinCost: 100,
        ),
        isFalse,
      );
    });
  });
}
