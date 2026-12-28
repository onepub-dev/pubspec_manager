import 'dart:io';

import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('large mixed pubspec parses, mutates and saves losslessly', () {
    final input = StringBuffer('''
name: example
description: >-
  A folded description
environment:
  sdk: '>=3.0.0 <4.0.0'
dependencies:
''');
    for (var i = 0; i < 1000; i++) {
      if (i % 7 == 0) {
        input.writeln('  # Dependency $i');
      }
      if (i % 10 == 0) {
        input
          ..writeln('  package$i:')
          ..writeln('    hosted: https://example.com')
          ..writeln("    version: '>=1.0.0 <2.0.0'");
      } else {
        input.writeln('  package$i: ^1.0.0');
      }
    }
    input.write('''
dev_dependencies:
  test: ^1.0.0
unknown:
  flag: true
  text: 'keep # literal' # keep comment
''');
    final original = input.toString();
    final pubspec = PubSpec.loadFromString(original);
    expect(pubspec.dependencies.length, 1000);
    expect(pubspec.toString(), original);

    (pubspec.dependencies['package1']! as DependencyVersioned)
        .versionConstraint = '>=1.5.0';
    final updated = pubspec.toString();
    expect(updated,
        original.replaceFirst('  package1: ^1.0.0', "  package1: '>=1.5.0'"));
    expect(PubSpec.loadFromString(updated).toString(), updated);
    expect(
        ((loadYaml(updated) as YamlMap)['dependencies'] as YamlMap)['package1'],
        '>=1.5.0');

    final temp = Directory.systemTemp.createTempSync('pubspec_large_');
    try {
      final file = File('${temp.path}/pubspec.yaml');
      pubspec.saveTo(file.path);
      final expected =
          Platform.isWindows ? updated.replaceAll('\n', '\r\n') : updated;
      expect(file.readAsStringSync(), expected);
      pubspec.save();
      expect(file.readAsStringSync(), expected);
    } finally {
      temp.deleteSync(recursive: true);
    }
  });
}
