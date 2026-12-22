import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/shared/widgets/beta_feedback_overlay.dart';

void main() {
  test('quick feedback uses the checklist callable contract', () {
    final sections = buildQuickBetaFeedbackSections(
      category: 'bug',
      message: 'Camera button did not respond.',
      route: '/rooms/room-a',
    );

    expect(sections, [
      {
        'title': 'Quick Feedback',
        'items': [
          {
            'label': 'bug',
            'status': 'untested',
            'note': 'Route: /rooms/room-a\nCamera button did not respond.',
          },
        ],
      },
    ]);
  });
}
