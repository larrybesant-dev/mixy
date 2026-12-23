import 'package:flutter_test/flutter_test.dart';

import '../tools/run_advisory_analyzer.dart';

void main() {
  test('accepts analyzer success', () {
    expect(
      advisoryAnalyzerExitCode(analyzerExitCode: 0, machineOutput: ''),
      0,
    );
  });

  test('accepts info-only analyzer diagnostics', () {
    expect(
      advisoryAnalyzerExitCode(
        analyzerExitCode: 2,
        machineOutput: 'Analyzing...\n'
            'INFO|LINT|deprecated_member_use|lib/example.dart|1|1|1|message\n'
            '1 issue found.',
      ),
      0,
    );
  });

  test('rejects warning and error diagnostics', () {
    for (final severity in ['WARNING', 'ERROR']) {
      expect(
        advisoryAnalyzerExitCode(
          analyzerExitCode: 2,
          machineOutput:
              '$severity|STATIC_WARNING|code|lib/example.dart|1|1|1|message',
        ),
        2,
      );
    }
  });

  test('rejects unexpected analyzer failures', () {
    expect(
      advisoryAnalyzerExitCode(
        analyzerExitCode: 1,
        machineOutput: 'Analyzer failed to start',
      ),
      1,
    );
  });
}
