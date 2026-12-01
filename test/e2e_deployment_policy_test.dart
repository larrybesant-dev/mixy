import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _jobBody(String workflow, String jobName) {
  final jobStart = RegExp(
    '^  ${RegExp.escape(jobName)}:' r'[ \t]*\r?$',
    multiLine: true,
  ).firstMatch(workflow);
  expect(jobStart, isNotNull, reason: jobName);

  final remaining = workflow.substring(jobStart!.end);
  final nextJob = RegExp(r'^  [a-zA-Z0-9_-]+:[ \t]*\r?$', multiLine: true)
      .firstMatch(remaining);
  return nextJob == null ? remaining : remaining.substring(0, nextJob.start);
}

String _jobCondition(String job) {
  final condition = RegExp(
    r'^    if: \|\r?\n((?: {6}[^\r\n]*\r?\n)+)',
    multiLine: true,
  ).firstMatch(job);
  expect(condition, isNotNull);
  return condition!.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
}

void main() {
  test('only unmarked main and develop pushes can deploy', () {
    final workflow = File('.github/workflows/e2e-tests.yml').readAsStringSync();
    final e2eJob = _jobBody(workflow, 'e2e-tests');
    expect(e2eJob, contains('runs-on: ubuntu-24.04'));
    expect(e2eJob, isNot(contains('runs-on: ubuntu-latest')));
    expect(
      _jobCondition(_jobBody(workflow, 'deploy')),
      "success() && github.event_name == 'push' && "
      "!contains(github.event.head_commit.message, '[skip deploy]') && "
      "(github.ref == 'refs/heads/main' || "
      "github.ref == 'refs/heads/develop')",
    );
    expect(
      RegExp(r'^  schedule:[ \t]*\r?$', multiLine: true).hasMatch(workflow),
      isTrue,
    );
  });

  test('production deploy requires every release gate', () {
    final workflow = File('.github/workflows/deploy_firebase_hosting.yaml')
        .readAsStringSync();
    final releaseGatesJob = _jobBody(workflow, 'production_release_gates');
    final productionJob = _jobBody(workflow, 'build_and_deploy_production');

    expect(
      _jobCondition(releaseGatesJob),
      "(github.event_name == 'push' && github.ref == 'refs/heads/main') || "
      "(github.event_name == 'workflow_dispatch' && inputs.target == 'production')",
    );
    expect(
      releaseGatesJob,
      contains('bash tools/run_release_gate.sh tier0'),
    );
    expect(
      releaseGatesJob,
      contains('bash tools/run_release_gate.sh tier1'),
    );
    expect(releaseGatesJob, contains('npm --prefix functions run lint'));
    expect(releaseGatesJob, contains('npm --prefix functions test'));
    expect(
      releaseGatesJob,
      contains('npm --prefix functions run test:rules'),
    );
    expect(
      releaseGatesJob,
      contains('dart run tool/firestore_stream_ci_linter.dart'),
    );
    expect(productionJob, contains('needs: production_release_gates'));
    expect(
      _jobCondition(productionJob),
      "(github.event_name == 'push' && github.ref == 'refs/heads/main') || "
      "(github.event_name == 'workflow_dispatch' && inputs.target == 'production')",
    );
  });
}
