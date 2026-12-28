import 'dart:io';

import 'package:pub_semver/pub_semver.dart' as semver;
import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  const constraints = [
    '>1.0.0',
    '>=1.0.0 <2.0.0',
    '> 1.0.0',
    '  >=1.0.0 <2.0.0  ',
    '\t>=1.0.0',
    '>=1.0.0-alpha.1+build.55',
    '>=1.0.0\t<2.0.0',
    '<2.0.0',
    '^1.0.0',
    'any',
  ];

  for (final constraint in constraints) {
    test('constraints survive setters, builders and reload: $constraint', () {
      final spec = PubSpec.loadFromString('''
name: example
environment:
  sdk: ^3.0.0 # keep sdk comment
dependencies:
  existing: ^1.0.0 # keep dependency comment
dev_dependencies:
  hosted:
    hosted: https://example.com
    version: ^1.0.0 # keep hosted comment
''');
      spec.environment.set(sdk: constraint, flutter: constraint);
      (spec.dependencies['existing']! as DependencyVersioned)
          .versionConstraint = constraint;
      (spec.devDependencies['hosted']! as DependencyVersioned)
          .versionConstraint = constraint;
      spec.dependencies.add(DependencyBuilderPubHosted(
          name: 'added', versionConstraint: constraint));
      spec.dependencyOverrides.add(DependencyBuilderAltHosted(
          name: 'override_added',
          hostedUrl: 'https://example.com',
          versionConstraint: constraint));

      final expected = semver.VersionConstraint.parse(constraint);
      final rendered = spec.toString();
      final parsed = loadYaml(rendered) as YamlMap;
      final section = loadYaml(spec.environment.toString()) as YamlMap;
      for (final value in [
        _lookup(parsed, 'environment.sdk'),
        _lookup(parsed, 'environment.flutter'),
        _lookup(parsed, 'dependencies.existing'),
        _lookup(parsed, 'dependencies.added'),
        _lookup(parsed, 'dev_dependencies.hosted.version'),
        _lookup(parsed, 'dependency_overrides.override_added.version'),
        _lookup(section, 'environment.sdk'),
        _lookup(section, 'environment.flutter'),
      ]) {
        expect(value, isA<String>());
        expect(semver.VersionConstraint.parse(value! as String), expected);
      }
      expect(rendered, contains('# keep sdk comment'));
      expect(rendered, contains('# keep dependency comment'));
      expect(rendered, contains('# keep hosted comment'));
      final reloaded = PubSpec.loadFromString(rendered);
      expect(reloaded.environment.sdkConstraint, expected);
      expect(reloaded.environment.flutterConstraint, expected);
      expect(reloaded.toString(), rendered);
      expect(spec.toString(), rendered);

      final constructed = PubSpec(
          name: 'example',
          environment:
              EnvironmentBuilder(sdk: constraint, flutter: constraint));
      final yaml = loadYaml(constructed.toString()) as YamlMap;
      expect(
          semver.VersionConstraint.parse(
              _lookup(yaml, 'environment.sdk')! as String),
          expected);
      expect(
          semver.VersionConstraint.parse(
              _lookup(yaml, 'environment.flutter')! as String),
          expected);
    });
  }

  test('add missing alternate-hosted version with subsequent edits', () {
    final spec = PubSpec.loadFromString('''
name: example
dependencies:
  first:
    hosted: https://example.com
  # keep second comment
  second: ^1.0.0
''');
    (spec.dependencies['first']! as DependencyAltHosted)
      ..versionConstraint = '>=1.0.0 <2.0.0'
      ..versionConstraint = '>=1.1.0 <2.0.0';

    (spec.devDependencies.add(DependencyBuilderAltHosted(
            name: 'third',
            hostedUrl: 'https://example.com')) as DependencyAltHosted)
        .versionConstraint = '>=2.0.0';

    spec.devDependencies.add(DependencyBuilderPubHosted(
        name: 'fourth', versionConstraint: '^1.0.0'));
    final rendered = spec.toString();
    final yaml = loadYaml(rendered) as YamlMap;
    expect(_lookup(yaml, 'dependencies.first.version'), '>=1.1.0 <2.0.0');
    expect(_lookup(yaml, 'dependencies.second'), '^1.0.0');
    expect(_lookup(yaml, 'dev_dependencies.third.version'), '>=2.0.0');
    expect(_lookup(yaml, 'dev_dependencies.fourth'), '^1.0.0');
    expect(rendered, contains('# keep second comment'));
    expect(PubSpec.loadFromString(rendered).toString(), rendered);

    spec.dependencies.remove('first');
    expect((loadYaml(spec.toString()) as YamlMap)['dependencies'],
        {'second': '^1.0.0'});
  });

  test('already-quoted ranges and valid unrelated YAML remain unchanged', () {
    const content = '''
name: example
description: >- # preserve header
  This is a folded block
environment:
  sdk: ">=3.0.0 <4.0.0" # preserve double quotes
  flutter: '>=1.0.0'
dependencies:
  a: null
  b: "^1.0.0"
  c: any
unrecognised:
  enabled: true
  missing: null
  literal: '|'
  folded: >+
    untouched
  text: 'ordinary # literal' # preserve comments
''';
    final original = loadYaml(content);
    final rendered = PubSpec.loadFromString(content).toString();
    expect(rendered, content);
    expect(loadYaml(rendered), original);
  });

  test('save and repeated save preserve content and platform newlines', () {
    final directory = Directory.systemTemp.createTempSync('pubspec_range_');
    try {
      final file = File('${directory.path}/pubspec.yaml')..writeAsStringSync('''
name: example
environment:
  sdk: ^3.0.0 # comment
dependencies:
  d: ^1.0.0
''');
      final spec = PubSpec.loadFromPath(file.path);
      spec.environment.sdk = ' >=3.0.0 <4.0.0 ';
      (spec.dependencies['d']! as DependencyVersioned).versionConstraint =
          ' >=1.0.0 <2.0.0 ';
      spec.save();
      final once = file.readAsStringSync();
      final parsed = loadYaml(once) as YamlMap;
      expect(_lookup(parsed, 'environment.sdk'), '>=3.0.0 <4.0.0');
      expect(_lookup(parsed, 'dependencies.d'), '>=1.0.0 <2.0.0');
      spec.save();
      expect(file.readAsStringSync(), once);
      PubSpec.loadFromPath(file.path).save();
      expect(file.readAsStringSync(), once);
      final terminator = Platform.isWindows ? '\r\n' : '\n';
      expect(once, endsWith(terminator));
      expect(once.replaceAll(terminator, ''), isNot(contains('\n')));
    } finally {
      directory.deleteSync(recursive: true);
    }
  });
}

Object? _lookup(YamlMap yaml, String path) {
  Object? value = yaml;
  for (final key in path.split('.')) {
    value = (value! as YamlMap)[key];
  }
  return value;
}
