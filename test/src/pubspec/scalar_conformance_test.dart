import 'package:pub_semver/pub_semver.dart' as semver;
import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('quoted publish_to none is never classified as publishable', () {
    for (final value in ['none', "'none'", '"none"']) {
      final spec = PubSpec.loadFromString('name: sample\npublish_to: $value\n');
      expect(spec.publishTo.isNone(), isTrue);
      expect(spec.publishTo.isPubDev(), isFalse);
      expect(spec.toString(), 'name: sample\npublish_to: $value\n');
    }

    for (final value in ['', 'null', '~']) {
      final spec = PubSpec.loadFromString('name: sample\npublish_to: $value\n');
      expect(spec.publishTo.isPubDev(), isTrue);
      expect(spec.publishTo.isNone(), isFalse);
    }
  });

  test('quoted Flutter SDK source is recognised', () {
    for (final sdk in ['flutter', "'flutter'", '"flutter"']) {
      final spec = PubSpec.loadFromString('''
name: sample
dependencies:
  flutter:
    sdk: $sdk
''');
      expect(spec.environment.isFlutterPackage, isTrue);
    }
  });

  test('quoted version setters and missing semversion setter are valid YAML',
      () {
    final spec = PubSpec(name: 'sample');
    spec.version.setSemVersion(semver.Version(1, 2, 3));
    expect(spec.version.semVersion, semver.Version(1, 2, 3));
    for (final version in ["'1.2.4'", '"1.2.5"']) {
      spec.version.set(version);
      final rendered = spec.toString();
      expect(rendered, contains('version: $version'));
      final reloaded = PubSpec.loadFromString(rendered);
      expect(reloaded.version.semVersion, spec.version.semVersion);
      expect(reloaded.toString(), rendered);
    }
  });

  test('single-line description is written as text for YAML indicator cases',
      () {
    for (final description in [
      'OnePub: package hosting',
      'OnePub # library',
      "OnePub: it's a library # details",
      '>1.0.0 support',
      'true',
      '123',
      '[one, two]',
      'null',
      "'literal quotes'",
    ]) {
      final p = PubSpec(name: 'sample', description: description);
      expect((loadYaml(p.toString()) as YamlMap)['description'], description);
      expect(p.description.value, description);
      final updated = PubSpec.loadFromString(
          'name: sample\ndescription: original # note\n');
      updated.description.set(description);
      expect((loadYaml(updated.toString()) as YamlMap)['description'],
          description);
      expect(updated.description.value, description);
      expect(updated.toString(), contains('# note'));
      final reloaded = PubSpec.loadFromString(updated.toString());
      expect(reloaded.description.value, description);
      expect(reloaded.toString(), updated.toString());
    }
  });

  test('exact decoded block description is available separately', () {
    final spec = PubSpec.loadFromString('''
name: sample
description: >-
  First line
  Second line
  # literal text inside block
''');
    expect(spec.description.yamlValue,
        'First line Second line # literal text inside block');
  });
}
