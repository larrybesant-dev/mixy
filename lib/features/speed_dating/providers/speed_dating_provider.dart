import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../services/discovery_stream_service.dart';
import '../../../services/moderation_service.dart';
import '../../../services/speed_dating_gateway.dart';
import '../../../services/speed_dating_functions_gateway.dart';
import '../services/speed_dating_service.dart';

final speedDatingServiceProvider = Provider<SpeedDatingService>((ref) {
  final firestore = ref.watch(firestoreProvider);
  return SpeedDatingService(
    firestore: firestore,
    moderationService: ModerationService(firestore: firestore),
    functionsGateway: createSpeedDatingFunctionsGateway(
      functions: ref.watch(firebaseFunctionsProvider),
    ),
    streamService: DiscoveryStreamService(firestore: firestore),
    gateway: ref.watch(speedDatingGatewayProvider),
  );
});
