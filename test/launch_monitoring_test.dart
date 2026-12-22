import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/core/telemetry/launch_monitoring.dart';

void main() {
  test('uncaught error metadata is populated, bounded, and PII-free', () {
    final metadata = buildUncaughtErrorMetadata(
      error: StateError(
        'Failure for tester@example.com with '
        '${'secretTokenValue'.padRight(40, 'x')} ${'detail'.padRight(300, 'x')}',
      ),
      stackTrace: StackTrace.fromString(
        '#0 fail (https://mixvy-v2.web.app/main.dart.js?token=private:10)\n'
        r'#1 next (C:\Users\Larry\source\main.dart:20)'
        '\n'
        '#2 ignored (/home/larry/source/main.dart:30)',
      ),
      route: '/rooms/room/example?email=tester@example.com#private',
      buildVersion: 'release-${'v'.padRight(100, '1')}',
    );

    expect(metadata.keys, <String>[
      'errorType',
      'errorMessage',
      'route',
      'buildVersion',
      'stackFrames',
    ]);
    expect(metadata['errorType'], 'StateError');
    expect(
        (metadata['errorMessage']! as String).length, lessThanOrEqualTo(240));
    expect(metadata['errorMessage'], isNot(contains('tester@example.com')));
    expect(metadata['errorMessage'], contains('[redacted-email]'));
    expect(metadata['errorMessage'], contains('[redacted-token]'));
    expect(metadata['route'], '/rooms/room/example');
    expect((metadata['buildVersion']! as String).length, lessThanOrEqualTo(80));

    final stackFrames = metadata['stackFrames']! as List<String>;
    expect(stackFrames, hasLength(2));
    expect(stackFrames.every((frame) => frame.length <= 240), isTrue);
    expect(stackFrames.first, contains('[redacted-url]'));
    expect(stackFrames[1], contains(r'C:\Users\[redacted]'));
    expect(stackFrames.join(), isNot(contains('Larry')));
  });
}
