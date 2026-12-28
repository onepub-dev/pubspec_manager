import 'dart:io';

import 'package:pubspec_manager/pubspec_manager.dart';

/// Generate a mixed workload with comments, hosted dependencies, version
/// ranges, an unknown YAML section and a single edited dependency.
String _fixture(int dependencyCount) {
  final buffer = StringBuffer('''
name: benchmark
version: 1.0.0
description: Benchmark generated data
environment:
  sdk: '>=3.0.0 <4.0.0' # source comment
dependencies:
''');
  for (var i = 0; i < dependencyCount; i++) {
    if (i % 7 == 0) {
      buffer.writeln('  # Dependency $i');
    }
    if (i % 10 == 0) {
      buffer
        ..writeln('  p$i:')
        ..writeln('    hosted: https://example.com')
        ..writeln("    version: '>=1.0.0 <2.0.0'");
    } else {
      final version = i % 3 == 0 ? "'>=1.0.0 <2.0.0'" : '^1.0.0';
      buffer.writeln('  p$i: $version');
    }
  }
  buffer.write('''
dev_dependencies:
  test: ^1.0.0
custom:
  scalar: >-
    foo
''');
  return buffer.toString();
}

/// Run an AOT executable to compare the same fixture between revisions:
/// dart compile exe tool/benchmark_pubspec.dart -o /tmp/benchmark_pubspec
/// /tmp/benchmark_pubspec 1000 parse 200
void main(List<String> args) {
  if (args.length != 3) {
    throw ArgumentError('Usage: benchmark_pubspec <count> <mode> <iterations>');
  }
  final count = int.parse(args[0]);
  final mode = args[1];
  final iterations = int.parse(args[2]);
  if (count < 2 || iterations < 1) {
    throw ArgumentError('Count must be >=2 and iterations must be >=1');
  }
  final input = _fixture(count);
  final pubspec = PubSpec.loadFromString(input);
  final directory = Directory.systemTemp.createTempSync('pubspec_benchmark_');
  final file = File('${directory.path}/pubspec.yaml');
  (pubspec.dependencies['p1']! as DependencyVersioned).versionConstraint =
      '>=1.0.0 <2.0.0';
  var checksum = 0;
  void run() {
    switch (mode) {
      case 'render':
        checksum += pubspec.toString().length;
      case 'parse':
        checksum += PubSpec.loadFromString(input).dependencies.length;
      case 'save':
        pubspec.saveTo(file.path);
        checksum += file.lengthSync();
      default:
        throw ArgumentError('Mode must be parse, render, or save.');
    }
  }

  try {
    for (var i = 0; i < 3; i++) {
      run();
    }
    final watch = Stopwatch()..start();
    for (var i = 0; i < iterations; i++) {
      run();
    }
    watch.stop();
    print('$count $mode $iterations ${watch.elapsedMicroseconds / iterations} '
        '$checksum');
  } finally {
    directory.deleteSync(recursive: true);
  }
}
