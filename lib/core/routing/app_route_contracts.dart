class AppRouteSegments {
  const AppRouteSegments._();

  static const String homePostComments = 'post/:id/comments';
  static const String homeStories = 'stories/:userId';
  static const String homeExplore = 'explore';
  static const String roomsCam = 'cam';
  static const String profileGroup = 'group/:id';
  static const String profileCreateGroup = 'create-group';
  static const String profileManageTopEight = 'manage-top-8';
  static const String profilePendingRequests = 'pending-requests';
  static const String profileWallet = 'wallet';
  static const String profileReferrals = 'referrals';
}

class AppRouteLocations {
  const AppRouteLocations._();

  static const String createGroup = '/profile/create-group';
  static const String explore = '/home/explore';
  static const String manageTopEight = '/profile/manage-top-8';
  static const String pendingRequests = '/profile/pending-requests';
  static const String wallet = '/profile/wallet';
  static const String referrals = '/profile/referrals';
  static const String whisper = '/whisper';

  static String group(String groupId) =>
      '/profile/group/${Uri.encodeComponent(groupId)}';

  static String story(String userId) =>
      '/home/stories/${Uri.encodeComponent(userId)}';

  static String postComments(String postId) =>
      '/home/post/${Uri.encodeComponent(postId)}/comments';

  static String cam(String userId) => Uri(
        path: '/rooms/cam',
        queryParameters: <String, String>{'userId': userId},
      ).toString();

  static String whisperForUser(String userId) => Uri(
        path: whisper,
        queryParameters: <String, String>{'userId': userId},
      ).toString();
}
