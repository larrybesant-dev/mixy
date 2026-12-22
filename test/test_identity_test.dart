import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/core/testing/test_identity.dart';

void main() {
  test('recognizes automated identities by exact prefix or explicit marker',
      () {
    expect(
      isAutomatedTestIdentity(email: 'mixvy-e2e-run-w0@example.com'),
      isTrue,
    );
    expect(
      isAutomatedTestIdentity(displayName: 'MIXVY-E2E-run-w1'),
      isTrue,
    );
    expect(isAutomatedTestIdentity(isTestAccount: true), isTrue);
  });

  test('does not hide ordinary users containing e2e elsewhere', () {
    expect(
      isAutomatedTestIdentity(email: 'real-mixvy-e2e-user@example.com'),
      isFalse,
    );
    expect(isAutomatedTestIdentity(username: 'curve'), isFalse);
  });
}
