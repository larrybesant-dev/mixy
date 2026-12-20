import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';

final roomFollowerIdsProvider =
    StreamProvider.autoDispose.family<List<String>, String>((ref, roomId) {
  final normalizedRoomId = roomId.trim();
  if (normalizedRoomId.isEmpty) {
    return Stream<List<String>>.value(const <String>[]);
  }

  return ref
      .watch(firestoreProvider)
      .collection('rooms')
      .doc(normalizedRoomId)
      .collection('followers')
      .limit(2000)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs.map((doc) => doc.id).toList(growable: false),
      );
});
