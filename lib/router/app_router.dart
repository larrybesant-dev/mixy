import 'dart:async';

import 'package:mixvy/presentation/rooms/browser/room_browser_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:mixvy/core/flags/feature_flags.dart';
import 'package:mixvy/core/routing/app_route_contracts.dart';
import 'package:mixvy/core/routing/browser_location.dart';
import 'package:mixvy/core/routing/redirect_logic.dart';
import 'package:mixvy/core/routing/redirect_trace.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'package:mixvy/features/after_dark/providers/after_dark_provider.dart';
import 'package:mixvy/features/auth/register_screen.dart';
import 'package:mixvy/features/auth/screens/login_screen.dart';
import 'package:mixvy/features/auth/screens/forgot_password_screen.dart';
import 'package:mixvy/features/beta/beta_feedback_screen.dart';
import 'package:mixvy/features/beta/beta_tester_provider.dart';
import 'package:mixvy/features/follow/screens/follow_screens.dart';
import 'package:mixvy/features/friends/screens/friends_list_screen.dart';
import 'package:mixvy/features/messaging/screens/chat_screen.dart';
import 'package:mixvy/features/messaging/screens/create_group_chat_screen.dart';
import 'package:mixvy/features/messaging/screens/new_message_screen.dart';
import 'package:mixvy/features/messaging/screens/whisper_popout_screen.dart';
import 'package:mixvy/features/bookmarks/screens/bookmarks_screen.dart';
import 'package:mixvy/features/groups/screens/group_details_screen.dart';
import 'package:mixvy/features/groups/screens/groups_screen.dart';
import 'package:mixvy/features/posts/screens/create_post_screen.dart';
import 'package:mixvy/features/posts/screens/post_comments_screen.dart';
import 'package:mixvy/features/payments/payments_screen.dart';
import 'package:mixvy/features/payments/wallet_screen.dart';
import 'package:mixvy/features/payments/referrals_screen.dart';
import 'package:mixvy/features/payments/vip_screen.dart';
import 'package:mixvy/features/payments/screens/admin_entitlement_viewer_screen.dart';
import 'package:mixvy/features/profile/edit_profile_screen.dart';
import 'package:mixvy/features/profile/user_profile_screen.dart';
import 'package:mixvy/features/top_eight/top_eight_management_screen.dart';
import 'package:mixvy/features/connections/pending_requests_screen.dart';
import 'package:mixvy/features/groups/screens/create_group_screen.dart';
import 'package:mixvy/features/room/screens/cam_popout_screen.dart';
import 'package:mixvy/features/search/screens/search_screen.dart';
import 'package:mixvy/features/social/screens/explore_screen.dart';
import 'package:mixvy/features/social/screens/social_hub_screen.dart';
import 'package:mixvy/features/speed_dating/screens/speed_dating_screen.dart';
import 'package:mixvy/features/discovery/index.dart';
import 'package:mixvy/features/room/screens/create_room_screen.dart';
import 'package:mixvy/features/stories/screens/create_story_screen.dart';
import 'package:mixvy/features/stories/screens/story_viewer_screen.dart';
import 'package:mixvy/features/trending/screens/trending_screen.dart';
import 'package:mixvy/features/verification/screens/verification_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_age_gate_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_create_lounge_screen.dart';
import 'package:mixvy/features/after_dark/screens/creator_subscription_screen.dart';
import 'package:mixvy/features/after_dark/screens/creator_marketplace_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_safety_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_home_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_lounges_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_pin_screen.dart';
import 'package:mixvy/features/after_dark/screens/after_dark_profile_screen.dart';
import 'package:mixvy/features/after_dark/widgets/after_dark_shell.dart';
import 'package:mixvy/presentation/screens/notifications_screen.dart';
import 'package:mixvy/features/auth/providers/admin_provider.dart';
import 'package:mixvy/presentation/screens/account_center_screen.dart';
import 'package:mixvy/presentation/screens/app_info_screen.dart';
import 'package:mixvy/presentation/screens/feature_degraded_screen.dart';
import 'package:mixvy/presentation/screens/legal_privacy_screen.dart';
import 'package:mixvy/presentation/screens/legal_terms_screen.dart';
import 'package:mixvy/presentation/screens/moderation_dashboard_screen.dart';
import 'package:mixvy/presentation/screens/support_screen.dart';
import 'package:mixvy/features/onboarding/onboarding_screen.dart';
import 'package:mixvy/models/room_model.dart';
import 'package:mixvy/observability/realtime_ops_screen.dart';
import 'package:mixvy/models/user_model.dart';
import 'package:mixvy/presentation/providers/user_provider.dart';
import 'package:mixvy/presentation/screens/settings_screen.dart';
import 'package:mixvy/features/room/presentation/call_screen.dart';
import 'package:mixvy/features/room/presentation/live_room_screen.dart';
import 'package:mixvy/features/room/providers/camera_viewer_presence_provider.dart';
import 'package:mixvy/features/room/providers/participant_providers.dart';
import 'package:mixvy/features/room/providers/room_session_provider.dart';
import 'package:mixvy/features/room/providers/room_webrtc_provider.dart';
import 'package:mixvy/features/room/room_controller.dart';
import 'package:mixvy/features/dashboard/dashboard_screen.dart';
import 'package:mixvy/features/messaging/screens/messages_screen.dart';
import 'package:mixvy/features/messaging/providers/messenger_window_provider.dart';
import 'package:mixvy/shared/widgets/primary_navigation_shell.dart';
import 'package:mixvy/services/diagnostic_logger.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'mixvy-root-navigator',
);

String? _profileDeepLinkLock;
DateTime? _profileDeepLinkLockSetAt;
const Duration _profileDeepLinkLockTtl = Duration(seconds: 25);

final _activeRoomLeaveInProgressProvider = StateProvider.autoDispose<bool>(
  (ref) => false,
);

class _RouterDiagnosticLogger with DiagnosticLogger {}

final _routerDiagnosticLogger = _RouterDiagnosticLogger();

Future<void> _leaveActiveRoomFromShell({
  required BuildContext context,
  required WidgetRef ref,
  required String roomId,
  required String userId,
}) async {
  final progress = ref.read(_activeRoomLeaveInProgressProvider.notifier);
  if (ref.read(_activeRoomLeaveInProgressProvider)) return;
  progress.state = true;
  Object? leaveError;
  try {
    if (userId.isNotEmpty) {
      await ref
          .read(cameraViewerPresenceServiceProvider)
          .clearActiveViews(roomId: roomId, viewerId: userId);
    }
    await ref.read(roomControllerProvider(roomId).notifier).leaveRoom();
  } catch (error, stackTrace) {
    leaveError = error;
    _routerDiagnosticLogger.logError(
      'Failed to leave active room from navigation banner',
      error: error,
      metadata: {
        'room_id': roomId,
        'user_id': userId,
        'stack_trace': stackTrace.toString(),
      },
    );
  } finally {
    try {
      await ref.read(activeRoomWebRTCProvider(roomId).notifier).disconnect();
    } catch (error, stackTrace) {
      leaveError ??= error;
      _routerDiagnosticLogger.logError(
        'Failed to disconnect active room media from navigation banner',
        error: error,
        metadata: {
          'room_id': roomId,
          'user_id': userId,
          'stack_trace': stackTrace.toString(),
        },
      );
    }
    ref.read(roomSessionProvider(roomId).notifier).reset();
    if (ref.read(activeRoomIdProvider) == roomId) {
      ref.read(activeRoomIdProvider.notifier).state = null;
    }
    progress.state = false;
  }
  if (leaveError != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'You disconnected, but some room cleanup could not be completed.',
        ),
      ),
    );
  }
}

bool _isTargetedProfileDeepLink(String path) {
  if (path == '/profile/edit') {
    return true;
  }
  final profileIdMatch = RegExp(r'^/profile/[^/]+$').hasMatch(path);
  if (!profileIdMatch) {
    return false;
  }
  // Exclude known nested static profile routes.
  return path != '/profile/settings' &&
      path != '/profile/friends' &&
      path != '/profile/social' &&
      path != '/profile/pending-requests' &&
      path != '/profile/manage-top-8' &&
      path != '/profile/groups' &&
      path != '/profile/payments' &&
      path != '/profile/wallet' &&
      path != '/profile/referrals' &&
      path != '/profile/vip' &&
      path != '/profile/account' &&
      path != '/profile/about' &&
      path != '/profile/verification' &&
      path != '/profile/moderation' &&
      path != '/profile/admin-entitlements';
}

void _setProfileDeepLinkLock(String path) {
  _profileDeepLinkLock = path;
  _profileDeepLinkLockSetAt = DateTime.now();
}

String? _activeProfileDeepLinkLock() {
  final locked = _profileDeepLinkLock;
  final at = _profileDeepLinkLockSetAt;
  if (locked == null || at == null) {
    return null;
  }
  if (DateTime.now().difference(at) > _profileDeepLinkLockTtl) {
    _profileDeepLinkLock = null;
    _profileDeepLinkLockSetAt = null;
    return null;
  }
  return locked;
}

bool hasCoreUserIdentityChanged(UserModel? previous, UserModel? next) {
  return previous?.id != next?.id ||
      previous?.username != next?.username ||
      previous?.avatarUrl != next?.avatarUrl;
}

class _RouterRefreshNotifier extends ChangeNotifier {
  AuthState _authState = const AuthState();
  UserModel? _currentUser;
  bool _isAdmin = false;
  bool _isAfterDarkSessionActive = false;
  bool _isReady = false;

  AuthState get authState => _authState;
  UserModel? get currentUser => _currentUser;
  bool get isAdmin => _isAdmin;
  bool get isAfterDarkSessionActive => _isAfterDarkSessionActive;
  bool get isReady => _isReady;

  void init({
    required AuthState authState,
    required UserModel? currentUser,
    required bool isAdmin,
    required bool isAfterDarkSessionActive,
  }) {
    _authState = authState;
    _currentUser = currentUser;
    _isAdmin = isAdmin;
    _isAfterDarkSessionActive = isAfterDarkSessionActive;
  }

  void markReady() {
    if (_isReady) return;
    _isReady = true;
    notifyListeners();
  }

  void updateAuthState(AuthState value) {
    if (_authState == value) return;
    _authState = value;
    if (!_isReady) return;
    notifyListeners();
  }

  void updateCurrentUser(UserModel? value) {
    final identityChanged = hasCoreUserIdentityChanged(_currentUser, value);
    _currentUser = value;
    if (!identityChanged) return;

    if (!_isReady) return;
    notifyListeners();
  }

  void updateIsAdmin(bool value) {
    if (_isAdmin == value) return;
    _isAdmin = value;
    if (!_isReady) return;
    notifyListeners();
  }

  void updateAfterDarkSession(bool value) {
    if (_isAfterDarkSessionActive == value) return;
    _isAfterDarkSessionActive = value;
    if (!_isReady) return;
    notifyListeners();
  }
}

final _routerRefreshNotifierProvider = Provider<_RouterRefreshNotifier>((ref) {
  final notifier = _RouterRefreshNotifier();

  // Initialize with the current provider state before the router uses this notifier.
  notifier.init(
    authState: ref.read(authControllerProvider),
    currentUser: ref.read(userProvider),
    isAdmin: ref.read(isAdminProvider).valueOrNull ?? false,
    isAfterDarkSessionActive: ref.read(afterDarkSessionProvider),
  );

  ref.listen<AuthState>(
      authControllerProvider, (_, next) => notifier.updateAuthState(next),
      fireImmediately: false);
  ref.listen<UserModel?>(
      userProvider, (_, next) => notifier.updateCurrentUser(next),
      fireImmediately: false);
  ref.listen<AsyncValue<bool>>(isAdminProvider,
      (_, next) => notifier.updateIsAdmin(next.valueOrNull ?? false),
      fireImmediately: false);
  ref.listen<bool>(afterDarkSessionProvider,
      (_, next) => notifier.updateAfterDarkSession(next),
      fireImmediately: false);
  ref.onDispose(notifier.dispose);
  return notifier;
});

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ref.read(_routerRefreshNotifierProvider);

  Future<String?> afterDarkProtectedRedirect() async {
    if (refreshNotifier.isAfterDarkSessionActive) return null;
    final enabled = await ref.read(afterDarkEnabledProvider.future);
    return enabled ? '/after-dark/unlock' : '/after-dark/age-gate';
  }

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialRouterLocation(
      currentBrowserRoute(
        WidgetsBinding.instance.platformDispatcher.defaultRouteName,
      ),
    ),
    refreshListenable: refreshNotifier,
    errorBuilder: (context, state) => FeatureDegradedScreen(
      title: 'Page Not Found',
      message: state.error?.toString().isNotEmpty == true
          ? 'We could not open this route. ${state.error}'
          : 'The route you requested is unavailable or no longer exists.',
      primaryLabel: 'Go home',
      primaryRoute: '/home',
      icon: Icons.travel_explore_outlined,
    ),
    redirect: (context, state) {
      try {
        final authState = refreshNotifier.authState;
        final location = state.uri.path.isEmpty ? '/' : state.uri.path;
        final deepLink = state.uri.queryParameters['__dl'];

        if (_isTargetedProfileDeepLink(location)) {
          _setProfileDeepLinkLock(location);
        }

        final lockedProfileDeepLink = _activeProfileDeepLinkLock();
        if (location == '/' && lockedProfileDeepLink != null) {
          RedirectTrace.record(
            from: location,
            to: lockedProfileDeepLink,
            reason: 'profile_deep_link_lock_restore',
          );
          return lockedProfileDeepLink;
        }

        if (location == '/' &&
            deepLink != null &&
            deepLink.startsWith('/') &&
            !deepLink.startsWith('/?')) {
          if (_isTargetedProfileDeepLink(deepLink)) {
            _setProfileDeepLinkLock(deepLink);
          }
          RedirectTrace.record(
            from: location,
            to: deepLink,
            reason: 'root_restore_deep_link',
          );
          return deepLink;
        }

        // Handle web bootstrap lag safely without crashing
        // Allow auth routes (/auth, /register, /forgot-password, /onboarding) even during bootstrap
        final isAuthBootstrapRoute = location == '/auth' ||
            location == '/register' ||
            location == '/forgot-password' ||
            location == '/onboarding';

        if (!authState.isRoutingStable && !isAuthBootstrapRoute) {
          RedirectTrace.record(
            from: location,
            to: 'stay',
            reason: 'router_bootstrap_preserve_location',
          );
          return null; // Preserve deep link until auth state is fully resolved.
        }

        final isGuestRoomPreview = isWatchOnlyRoomPreview(state.uri);
        if (isGuestRoomPreview &&
            (authState.uid == null || authState.uid!.isEmpty)) {
          RedirectTrace.record(
            from: location,
            to: 'stay',
            reason: 'signed_out_watch_only_room_preview',
          );
          return null;
        }

        final evaluation = evaluateAppRedirectWithReason(
          matchedLocation: location,
          uid: authState.uid,
          authLoading: !authState.isRoutingStable,
          legalStateResolved: true,
          hasAcceptedLegal: true,
        );

        RedirectTrace.record(
            from: location,
            to: evaluation.redirectTo ?? 'stay',
            reason: evaluation.reason);
        return evaluation.redirectTo;
      } catch (e) {
        debugPrint('Suppressed web router bootstrap mismatch: $e');
        return '/auth';
      }
    },
    routes: [
      // Custom shell route that bypasses StatefulShellRoute limitations on web
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => _CustomShell(initialIndex: 0),
        routes: [
          GoRoute(
              path: 'notifications',
              name: 'notifications',
              builder: (context, state) => const NotificationsScreen()),
          GoRoute(
              path: 'search',
              name: 'search',
              builder: (context, state) => const ExploreScreen()),
          GoRoute(
              path: 'people',
              name: 'peopleSearch',
              builder: (context, state) => const SearchScreen()),
          GoRoute(
              path: AppRouteSegments.homeExplore,
              name: 'explore',
              builder: (context, state) => const ExploreScreen()),
          GoRoute(
              path: 'trending',
              name: 'trending',
              builder: (context, state) => const TrendingScreen()),
          GoRoute(
            path: 'bookmarks',
            name: 'bookmarks',
            redirect: (context, state) {
              final uid = refreshNotifier.authState.uid;
              return (uid == null || uid.isEmpty) ? '/auth' : null;
            },
            builder: (context, state) => BookmarksScreen(
              userId: refreshNotifier.authState.uid!,
            ),
          ),
          GoRoute(
            path: 'create-post',
            name: 'createPost',
            redirect: (context, state) {
              final uid = refreshNotifier.authState.uid;
              return (uid == null || uid.isEmpty) ? '/auth' : null;
            },
            builder: (context, state) {
              final user = refreshNotifier.currentUser;
              final uid = refreshNotifier.authState.uid!;
              final userId = user?.id ?? uid;
              return CreatePostScreen(
                  userId: userId,
                  username: user?.username ?? 'User',
                  avatarUrl: user?.avatarUrl);
            },
          ),
          GoRoute(
            path: AppRouteSegments.homePostComments,
            name: 'postComments',
            builder: (context, state) {
              final postId = state.pathParameters['id'] ?? '';
              if (postId.isEmpty) {
                return const FeatureDegradedScreen(
                    title: 'Comments unavailable',
                    message: 'Could not resolve a post id.',
                    primaryLabel: 'Go home',
                    primaryRoute: '/home',
                    icon: Icons.comment_bank_outlined);
              }
              return PostCommentsScreen(postId: postId);
            },
          ),
          GoRoute(
            path: 'create-story',
            name: 'createStory',
            redirect: (context, state) {
              final uid = refreshNotifier.authState.uid;
              return (uid == null || uid.isEmpty) ? '/auth' : null;
            },
            builder: (context, state) {
              final user = refreshNotifier.currentUser;
              final uid = refreshNotifier.authState.uid!;
              final userId = user?.id ?? uid;
              return CreateStoryScreen(
                  userId: userId,
                  username: user?.username ?? 'User',
                  avatarUrl: user?.avatarUrl);
            },
          ),
          GoRoute(
              path: AppRouteSegments.homeStories,
              name: 'storyViewer',
              builder: (context, state) => StoryViewerScreen(
                  userId: state.pathParameters['userId'] ?? '')),
          GoRoute(
              path: 'ops',
              name: 'realtimeOps',
              builder: (context, state) => const RealtimeOpsScreen()),
        ],
      ),
      GoRoute(
        path: '/messages',
        name: 'messages',
        redirect: (context, state) {
          final uid = refreshNotifier.authState.uid;
          return (uid == null || uid.isEmpty) ? '/auth' : null;
        },
        builder: (context, state) => _CustomShell(initialIndex: 1),
        routes: [
          GoRoute(
            path: 'new',
            name: 'newMessage',
            builder: (context, state) {
              final user = refreshNotifier.currentUser;
              final uid = refreshNotifier.authState.uid ?? '';
              return NewMessageScreen(
                  userId: user?.id ?? uid,
                  username: user?.username ?? 'User',
                  avatarUrl: user?.avatarUrl);
            },
          ),
          GoRoute(
            path: 'create-group-chat',
            name: 'createGroupChat',
            builder: (context, state) {
              final user = refreshNotifier.currentUser;
              final uid = refreshNotifier.authState.uid ?? '';
              return CreateGroupChatScreen(
                  userId: user?.id ?? uid, username: user?.username ?? 'User');
            },
          ),
          GoRoute(
            path: 'chat/:id',
            name: 'chat',
            builder: (context, state) {
              final user = refreshNotifier.currentUser;
              final conversationId = state.pathParameters['id'] ?? '';
              final uid = refreshNotifier.authState.uid ?? '';
              return ChatScreen(
                  conversationId: conversationId,
                  userId: user?.id ?? uid,
                  username: user?.username ?? 'Chat',
                  avatarUrl: user?.avatarUrl);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/rooms',
        name: 'rooms',
        builder: (context, state) => _CustomShell(initialIndex: 2),
        routes: [
          GoRoute(
              path: 'create',
              name: 'createRoom',
              builder: (context, state) => const CreateRoomScreen()),
          GoRoute(
              path: 'secure-call',
              name: 'secureCall',
              builder: (context, state) => const CallScreen()),
          GoRoute(
            path: 'room/:id',
            name: 'liveRoom',
            redirect: (context, state) {
              final previewRoom =
                  state.extra is RoomModel ? state.extra as RoomModel : null;
              final uid = refreshNotifier.authState.uid;
              // Adult room protection: require auth
              if ((previewRoom?.isAdult ?? false) &&
                  (uid == null || uid.isEmpty)) {
                return '/auth';
              }
              return null;
            },
            builder: (context, state) {
              final roomId = state.pathParameters['id'] ?? '';
              return LiveRoomScreen(
                roomId: roomId,
                previewOnly: state.uri.queryParameters['preview'] == '1',
              );
            },
          ),
          GoRoute(
              path: AppRouteSegments.roomsCam,
              name: 'camPopout',
              builder: (context, state) => CamPopoutScreen(
                  targetUserId: state.uri.queryParameters['userId'] ?? '')),
        ],
      ),
      GoRoute(
        path: '/speed-dating',
        name: 'speedDating',
        builder: (context, state) => _CustomShell(initialIndex: 3),
      ),
      GoRoute(
        path: '/discover',
        name: 'discover',
        builder: (context, state) => const PersistentDiscoveryScreen(),
      ),
      GoRoute(
        path: '/matches',
        name: 'matches',
        builder: (context, state) => const MatchesScreen(),
      ),
      GoRoute(
        path: '/history',
        name: 'history',
        builder: (context, state) => const MatchHistoryScreen(),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        redirect: (context, state) {
          final authState = refreshNotifier.authState;
          if (!authState.isRoutingStable) {
            RedirectTrace.record(
              from: state.uri.path,
              to: 'stay',
              reason: 'profile_guard_wait_for_routing_stable',
            );
            return null;
          }

          final uid = refreshNotifier.authState.uid;
          if (uid == null || uid.isEmpty) {
            RedirectTrace.record(
              from: state.uri.path,
              to: '/auth',
              reason: 'profile_guard_missing_uid',
            );
            return '/auth';
          }
          return null;
        },
        builder: (context, state) => _CustomShell(initialIndex: 4),
        routes: [
          GoRoute(
              path: 'edit',
              name: 'editProfile',
              builder: (context, state) => EditProfileScreen(
                  initialTab:
                      int.tryParse(state.uri.queryParameters['tab'] ?? '') ??
                          0)),
          GoRoute(
              path: 'settings',
              name: 'profileSettings',
              builder: (context, state) => const _CustomShell(initialIndex: 5)),
          GoRoute(
              path: 'social',
              name: 'profileSocial',
              builder: (context, state) => SocialHubScreen(
                    initialTab: switch (state.uri.queryParameters['tab']) {
                      'requests' => 1,
                      'discover' => 2,
                      _ => 0,
                    },
                  )),
          GoRoute(
              path: 'friends',
              name: 'profileFriends',
              builder: (context, state) => const FriendListScreen()),
          GoRoute(
              path: 'followers/:id',
              name: 'profileFollowers',
              builder: (context, state) =>
                  FollowersScreen(userId: state.pathParameters['id'] ?? '')),
          GoRoute(
              path: 'following/:id',
              name: 'profileFollowing',
              builder: (context, state) =>
                  FollowingScreen(userId: state.pathParameters['id'] ?? '')),
          GoRoute(
              path: 'groups',
              name: 'profileGroups',
              builder: (context, state) =>
                  GroupsScreen(userId: refreshNotifier.authState.uid ?? '')),
          GoRoute(
            path: AppRouteSegments.profileGroup,
            name: 'groupDetails',
            builder: (context, state) {
              final groupId = state.pathParameters['id'] ?? '';
              if (groupId.isEmpty) {
                return const FeatureDegradedScreen(
                    title: 'Group unavailable',
                    message: 'Could not resolve a group id.',
                    primaryLabel: 'Go home',
                    primaryRoute: '/home',
                    icon: Icons.error_outline);
              }
              return GroupDetailsScreen(
                  groupId: groupId,
                  userId: refreshNotifier.authState.uid ?? '');
            },
          ),
          GoRoute(
              path: AppRouteSegments.profileCreateGroup,
              name: 'createGroup',
              builder: (context, state) => CreateGroupScreen(
                  userId: refreshNotifier.authState.uid ?? '')),
          GoRoute(
              path: AppRouteSegments.profileManageTopEight,
              name: 'manageTopEight',
              builder: (context, state) => const TopEightManagementScreen()),
          GoRoute(
              path: AppRouteSegments.profilePendingRequests,
              name: 'pendingRequests',
              builder: (context, state) => const PendingRequestsScreen()),
          GoRoute(
              path: 'verification',
              name: 'verification',
              builder: (context, state) => const _CustomShell(
                    initialIndex: 5,
                    content: VerificationScreen(),
                  )),
          GoRoute(
              path: 'account',
              name: 'account',
              builder: (context, state) => const _CustomShell(
                    initialIndex: 5,
                    content: AccountCenterScreen(),
                  )),
          GoRoute(
              path: 'about',
              name: 'about',
              builder: (context, state) => const _CustomShell(
                    initialIndex: 5,
                    content: AppInfoScreen(),
                  )),
          GoRoute(
            path: AppRouteSegments.profileWallet,
            name: 'wallet',
            builder: (context, state) => const _CustomShell(
              initialIndex: 5,
              content: WalletScreen(),
            ),
          ),
          GoRoute(
            path: AppRouteSegments.profileReferrals,
            name: 'referrals',
            builder: (context, state) => const _CustomShell(
              initialIndex: 5,
              content: ReferralsScreen(),
            ),
          ),
          GoRoute(
            path: 'payments',
            name: 'payments',
            redirect: (context, state) {
              if (!kPaymentsEnabled) return '/home';
              final uid = refreshNotifier.authState.uid;
              return (uid == null || uid.isEmpty) ? '/auth' : null;
            },
            builder: (context, state) => const _CustomShell(
              initialIndex: 5,
              content: PaymentsScreen(),
            ),
          ),
          GoRoute(
              path: 'vip',
              name: 'vip',
              redirect: (context, state) => kPaymentsEnabled ? null : '/home',
              builder: (context, state) => const VipScreen()),
          GoRoute(
            path: 'admin-entitlements',
            name: 'adminEntitlements',
            redirect: (context, state) {
              if (!refreshNotifier.isAdmin) return '/home';
              return null;
            },
            builder: (context, state) => const AdminEntitlementViewerScreen(),
          ),
          GoRoute(
            path: 'moderation',
            name: 'moderation',
            redirect: (context, state) {
              if (!refreshNotifier.isAdmin) return '/home';
              return null;
            },
            builder: (context, state) => const ModerationDashboardScreen(),
          ),
          GoRoute(
              path: ':id',
              name: 'userProfile',
              builder: (context, state) =>
                  UserProfileScreen(userId: state.pathParameters['id'] ?? '')),
        ],
      ),

      /// Root level routes
      GoRoute(
          path: '/',
          name: 'root',
          builder: (context, state) => _CustomShell(initialIndex: 0)),
      GoRoute(path: '/auth', builder: (context, state) => const LoginScreen()),
      GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterScreen()),
      GoRoute(
          path: '/forgot-password',
          builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingScreen()),
      GoRoute(
          path: '/legal/terms',
          name: 'legalTerms',
          builder: (context, state) => const LegalTermsScreen()),
      GoRoute(
          path: '/legal/privacy',
          name: 'legalPrivacy',
          builder: (context, state) => const LegalPrivacyScreen()),
      GoRoute(
          path: '/support',
          name: 'support',
          builder: (context, state) => const SupportScreen()),
      GoRoute(
        path: AppRouteLocations.whisper,
        name: 'whisperPopout',
        builder: (context, state) => WhisperPopoutScreen(
          targetUserId: state.uri.queryParameters['userId'] ?? '',
        ),
      ),

      // After Dark routes
      GoRoute(
          path: '/after-dark/setup',
          redirect: (context, state) => '/after-dark/age-gate'),
      GoRoute(
        path: '/after-dark',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: AfterDarkHomeScreen()),
      ),
      GoRoute(
        path: '/after-dark/age-gate',
        redirect: (context, state) async {
          final enabled = await ref.read(afterDarkEnabledProvider.future);
          return enabled ? '/after-dark/unlock' : null;
        },
        builder: (context, state) => const AfterDarkAgeGateScreen(),
      ),
      GoRoute(
        path: '/after-dark/pin-setup',
        redirect: (context, state) async {
          final enabled = await ref.read(afterDarkEnabledProvider.future);
          if (enabled) return '/after-dark/unlock';
          return ref.read(afterDarkSetupAuthorizedProvider)
              ? null
              : '/after-dark/age-gate';
        },
        builder: (context, state) => const AfterDarkPinScreen.setup(),
      ),
      GoRoute(
        path: '/after-dark/unlock',
        redirect: (context, state) async {
          final enabled = await ref.read(afterDarkEnabledProvider.future);
          return enabled ? null : '/after-dark/age-gate';
        },
        builder: (context, state) => const AfterDarkPinScreen.unlock(),
      ),
      GoRoute(
        path: '/after-dark/lounges',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: AfterDarkLoungesScreen()),
      ),
      GoRoute(
        path: '/after-dark/profile',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: AfterDarkProfileScreen()),
      ),
      GoRoute(
        path: '/after-dark/create-lounge',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: AfterDarkCreateLoungeScreen()),
      ),
      GoRoute(
        path: '/after-dark/creator-subscriptions',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: CreatorSubscriptionScreen()),
      ),
      GoRoute(
        path: '/after-dark/creators',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: CreatorMarketplaceScreen()),
      ),
      GoRoute(
        path: '/after-dark/safety',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) =>
            const AfterDarkShell(child: AfterDarkSafetyScreen()),
      ),
      GoRoute(
        path: '/after-dark/creator-subscriptions/:creatorId',
        redirect: (context, state) => afterDarkProtectedRedirect(),
        builder: (context, state) => AfterDarkShell(
          child: CreatorSubscriptionScreen(
            creatorId: state.pathParameters['creatorId'],
          ),
        ),
      ),

      GoRoute(
        path: '/beta-feedback',
        builder: (context, state) => const _CustomShell(
          initialIndex: 6,
          content: BetaFeedbackScreen(),
        ),
      ),

      // Global redirects for deep links and legacy paths
      GoRoute(path: '/live', redirect: (context, state) => '/rooms'),
      GoRoute(
          path: '/create-room', redirect: (context, state) => '/rooms/create'),
      GoRoute(path: '/search', redirect: (context, state) => '/home/search'),
      GoRoute(
          path: '/notifications',
          redirect: (context, state) => '/home/notifications'),
      GoRoute(
          path: '/chat/:id',
          redirect: (context, state) =>
              '/messages/chat/${state.pathParameters['id']}'),
      GoRoute(
          path: '/room/:id',
          redirect: (context, state) =>
              '/rooms/room/${state.pathParameters['id']}'),
      GoRoute(
          path: '/edit-profile', redirect: (context, state) => '/profile/edit'),
      GoRoute(
          path: '/settings', redirect: (context, state) => '/profile/settings'),
      GoRoute(
          path: '/verification',
          redirect: (context, state) => '/profile/verification'),
      GoRoute(
          path: '/account', redirect: (context, state) => '/profile/account'),
      GoRoute(path: '/about', redirect: (context, state) => '/profile/about'),
      GoRoute(
          path: '/payments', redirect: (context, state) => '/profile/payments'),
      GoRoute(
          path: '/friends', redirect: (context, state) => '/profile/friends'),
      GoRoute(path: '/groups', redirect: (context, state) => '/profile/groups'),
    ],
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!refreshNotifier.isReady) {
      refreshNotifier.markReady();
    }
  });

  return router;
});

/// Custom shell implementation using IndexedStack for reliable web navigation
class _CustomShell extends ConsumerWidget {
  const _CustomShell({
    required this.initialIndex,
    this.content,
  });

  final int initialIndex;
  final Widget? content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(userProvider);
    final authState = ref.watch(authControllerProvider);
    final uid = currentUser?.id ?? authState.uid ?? '';
    final username = currentUser?.username ?? '';
    final showBetaFeedback =
        ref.watch(isBetaTesterProvider).valueOrNull ?? false;
    final activeRoomId = ref.watch(activeRoomIdProvider);
    final isLeavingActiveRoom = ref.watch(_activeRoomLeaveInProgressProvider);
    final activeRoomMap = activeRoomId == null
        ? null
        : ref.watch(roomDocStreamProvider(activeRoomId)).valueOrNull;
    final activeRoomName = activeRoomMap == null
        ? null
        : RoomModel.fromJson(activeRoomMap, activeRoomId!).name;

    // Simply use the initialIndex provided by the route
    // This is the most reliable way to determine which tab to display
    final displayIndex = initialIndex;

    return PrimaryNavigationShell(
      currentIndex: displayIndex,
      onSelected: (index) {
        final routes = [
          '/home',
          '/messages',
          '/rooms',
          '/speed-dating',
          '/profile',
          '/settings',
        ];
        if (index >= 0 && index < routes.length) {
          context.go(routes[index]);
        }
      },
      onFriendsSelected: () =>
          ref.read(messengerDesktopProvider.notifier).toggleBuddyList(),
      onDiscoverSelected: () => context.go('/profile/social?tab=discover'),
      showBetaFeedback: showBetaFeedback,
      onBetaFeedbackSelected: () => context.go('/beta-feedback'),
      activeRoomId: activeRoomId,
      activeRoomName: activeRoomName,
      isLeavingRoom: isLeavingActiveRoom,
      onLeaveRoom: activeRoomId == null || isLeavingActiveRoom
          ? null
          : () => unawaited(
                _leaveActiveRoomFromShell(
                  context: context,
                  ref: ref,
                  roomId: activeRoomId,
                  userId: uid,
                ),
              ),
      onReturnToRoom: activeRoomId == null
          ? null
          : () => context.go('/rooms/room/$activeRoomId'),
      child: content ??
          switch (displayIndex) {
            0 => const DashboardScreen(),
            1 => MessagesScreen(userId: uid, username: username),
            2 => const RoomBrowserScreen(),
            3 => const SpeedDatingScreen(),
            4 => UserProfileScreen(userId: uid),
            _ => const SettingsScreen(),
          },
    );
  }
}
