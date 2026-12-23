import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/core/routing/app_route_contracts.dart';

void main() {
  group('route locations', () {
    test('build canonical nested destinations', () {
      expect(AppRouteLocations.createGroup, '/profile/create-group');
      expect(AppRouteLocations.group('group-1'), '/profile/group/group-1');
      expect(AppRouteLocations.story('user-1'), '/home/stories/user-1');
      expect(
        AppRouteLocations.postComments('post-1'),
        '/home/post/post-1/comments',
      );
      expect(AppRouteLocations.manageTopEight, '/profile/manage-top-8');
      expect(AppRouteLocations.pendingRequests, '/profile/pending-requests');
      expect(AppRouteLocations.explore, '/home/explore');
    });

    test('encode pop-out query parameters', () {
      expect(
        AppRouteLocations.cam('user/a b'),
        '/rooms/cam?userId=user%2Fa+b',
      );
      expect(
        AppRouteLocations.whisperForUser('user/a b'),
        '/whisper?userId=user%2Fa+b',
      );
    });
  });

  test('audited route call sites use shared contracts', () {
    final expectedUsages = <String, List<String>>{
      'lib/features/groups/screens/groups_screen.dart': <String>[
        'AppRouteLocations.createGroup',
        'AppRouteLocations.group(group.id)',
      ],
      'lib/features/stories/widgets/stories_row.dart': <String>[
        'AppRouteLocations.story(userId)',
      ],
      'lib/features/feed/widgets/post_card.dart': <String>[
        'AppRouteLocations.postComments(post.id)',
      ],
      'lib/widgets/user_profile_popup.dart': <String>[
        'AppRouteLocations.cam(_normalizedUserId)',
      ],
      'lib/features/top_eight/top_eight_carousel.dart': <String>[
        'AppRouteLocations.manageTopEight',
      ],
      'lib/features/profile/profile_screen.dart': <String>[
        'AppRouteLocations.pendingRequests',
      ],
      'lib/features/social/screens/social_circle_screen.dart': <String>[
        'AppRouteLocations.explore',
      ],
      'lib/services/web_popout_service_web.dart': <String>[
        'AppRouteLocations.whisperForUser(userId)',
        'AppRouteLocations.cam(userId)',
      ],
    };

    for (final entry in expectedUsages.entries) {
      final source = File(entry.key).readAsStringSync();
      for (final usage in entry.value) {
        expect(source, contains(usage), reason: '${entry.key}: $usage');
      }
    }
  });

  test('router registrations share the audited route segments', () {
    final source = File('lib/router/app_router.dart').readAsStringSync();

    for (final segment in <String>[
      'AppRouteSegments.homePostComments',
      'AppRouteSegments.homeStories',
      'AppRouteSegments.homeExplore',
      'AppRouteSegments.roomsCam',
      'AppRouteSegments.profileGroup',
      'AppRouteSegments.profileCreateGroup',
      'AppRouteSegments.profileManageTopEight',
      'AppRouteSegments.profilePendingRequests',
      'path: AppRouteLocations.whisper',
    ]) {
      expect(source, contains(segment), reason: segment);
    }
  });

  test('malformed and legacy audited destinations do not return', () {
    final lib = Directory('lib');
    final source = lib
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .map((file) => file.readAsStringSync())
        .join('\n');

    for (final destination in <String>[
      '/create-groupif',
      '/whisperif',
      '/camif',
      "context.go('/stories/",
      "context.push('/post/",
      "context.push('/group/",
      "context.go('/cam?",
      "context.push('/manage-top-8",
      "context.push('/pending-requests",
      "context.go('/explore",
    ]) {
      expect(source, isNot(contains(destination)), reason: destination);
    }
  });
}
