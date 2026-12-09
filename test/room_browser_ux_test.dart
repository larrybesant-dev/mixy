import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/features/feed/widgets/live_room_card.dart';
import 'package:mixvy/models/room_model.dart';
import 'package:mixvy/presentation/rooms/browser/widgets/room_list_view.dart';
import 'package:mixvy/services/room_service.dart';

class _EmptyRoomService extends RoomService {
  _EmptyRoomService() : super(firestore: FakeFirebaseFirestore());

  @override
  Stream<List<RoomModel>> watchLiveRoomsByCategory({
    String? category,
    int limit = 30,
    bool includeAdultRooms = false,
  }) {
    return Stream.value(const <RoomModel>[]);
  }
}

void main() {
  testWidgets('room list keeps its category header pinned', (tester) async {
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomServiceProvider.overrideWithValue(_EmptyRoomService()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: RoomListView(
              category: null,
              categoryLabel: 'All Rooms',
              searchQuery: '',
              searchController: searchController,
              onBack: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final appBar = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
    expect(appBar.pinned, isTrue);
    expect(appBar.toolbarHeight, 64);
    expect(find.text('All Rooms'), findsOneWidget);
  });

  testWidgets('room card exposes button semantics and keyboard activation', (
    tester,
  ) async {
    var activationCount = 0;
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Center(
            child: SizedBox(
              width: 240,
              height: 188,
              child: LiveRoomCard(
                room: RoomModel(
                  id: 'room-a',
                  name: 'Chill Lounge',
                  hostId: '',
                ),
                onTap: () => activationCount += 1,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel('Join live room Chill Lounge'),
      findsOneWidget,
    );
    final card = find.byType(LiveRoomCard);
    final mouseRegion = tester.widget<MouseRegion>(
      find.descendant(of: card, matching: find.byType(MouseRegion)),
    );
    expect(mouseRegion.cursor, SystemMouseCursors.click);

    final focus = tester.widget<Focus>(
      find.descendant(of: card, matching: find.byType(Focus)),
    );
    focus.focusNode?.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(activationCount, 1);
    semantics.dispose();
  });
}
