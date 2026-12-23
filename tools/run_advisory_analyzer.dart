import 'dart:convert';
import 'dart:io';

int advisoryAnalyzerExitCode({
  required int analyzerExitCode,
  required String machineOutput,
}) {
  if (analyzerExitCode == 0) return 0;

  final diagnosticSeverities = const LineSplitter()
      .convert(machineOutput)
      .where((line) => line.trim().isNotEmpty)
      .map((line) => line.split('|').first)
      .where((severity) => const {
            'INFO',
            'WARNING',
            'ERROR',
          }.contains(severity))
      .toList();
  final containsOnlyInfos = diagnosticSeverities.isNotEmpty &&
      diagnosticSeverities.every((severity) => severity == 'INFO');

  if (analyzerExitCode == 2 && containsOnlyInfos) return 0;
  return analyzerExitCode;
}

Future<void> main() async {
  final result = await Process.run(
    Platform.resolvedExecutable,
    const ['analyze', '--format', 'machine', '--fatal-warnings', '.'],
  );
  final standardOutput = result.stdout.toString();
  final errorOutput = result.stderr.toString();

  stdout.write(standardOutput);
  stderr.write(errorOutput);

  final exitCode = advisoryAnalyzerExitCode(
    analyzerExitCode: result.exitCode,
    machineOutput: '$standardOutput$errorOutput',
  );
  if (exitCode == 0 && result.exitCode != 0) {
    stdout.writeln(
      'Analyzer reported info-level diagnostics only; continuing Tier 2.',
    );
  }

  exit(exitCode);
}
