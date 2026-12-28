import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mixvy/services/user_gateway.dart';
import '../../../models/user_model.dart';

String? publicUsernameFromProfileData(Map<String, dynamic>? data) {
  if (data == null) return null;
  for (final key in const ['username', 'displayName']) {
    final value = data[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
  }
  return null;
}

final publicUsernameProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, userId) async {
  final normalizedUserId = userId.trim();
  if (normalizedUserId.isEmpty) return null;
  final userGateway = ref.watch(userGatewayProvider);
  final snapshot = await userGateway.getPublicProfile(normalizedUserId);
  return publicUsernameFromProfileData(snapshot.data());
});

final userProvider = FutureProvider.family<UserModel?, String>((
  ref,
  userId,
) async {
  final userGateway = ref.watch(userGatewayProvider);
  final doc = await userGateway.getUser(userId);
  if (!doc.exists) return null;
  final data = doc.data();
  if (data == null) return null;
  return UserModel.fromJson({...data, 'id': doc.id});
});
