import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  const range = '>=1.0.0 <2.0.0';

  test('a version range set on an existing pubspec is quoted', () {
    final pubspec = PubSpec.loadFromString('''
name: a
environment:
  sdk: ^3.0.0 # sdk
dependencies:
  x: ^1.0.0
''');
    pubspec.environment.sdk = range;
    pubspec.environment.flutter = '>1.0.0';
    (pubspec.dependencies['x']! as DependencyVersioned).versionConstraint =
        range;
    pubspec.dependencies
        .add(DependencyBuilderPubHosted(name: 'y', versionConstraint: range));

    final yaml = loadYaml(pubspec.toString()) as YamlMap;
    expect(yaml['environment'], {'sdk': range, 'flutter': '>1.0.0'});
    expect(yaml['dependencies'], {'x': range, 'y': range});
  });

  test('a version range in a new pubspec is quoted', () {
    final pubspec = PubSpec(
      name: 'a',
      environment: EnvironmentBuilder(sdk: range),
    );

    final yaml = loadYaml(pubspec.toString()) as YamlMap;
    expect(yaml['environment'], {'sdk': range});
  });

  test('quoted ranges and block scalars are left alone', () {
    const content = '''
name: a
description: >-
  folded
environment:
  sdk: '>=1.0.0 <2.0.0'
''';
    expect(PubSpec.loadFromString(content).toString(), content);
  });
}
