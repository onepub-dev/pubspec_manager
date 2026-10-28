import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';

import '../util/read_file.dart';
import '../util/with_temp_file.dart';

void main() {
  for (final hasRoot in [true, false]) {
    test('publish_to ignores nested decoy (root present: $hasRoot)', () async {
      const prefix = 'name: demo\ncustom:\n  publish_to: none\n';
      final pubspec = PubSpec.loadFromString(
          '$prefix${hasRoot ? 'publish_to: https://example.invalid\n' : ''}');

      expect(pubspec.publishTo.missing, !hasRoot);
      expect(pubspec.publishTo.value, hasRoot ? 'https://example.invalid' : '');
      expect(pubspec.publishTo.isNone(), isFalse);
      expect(pubspec.publishTo.isPubDev(), !hasRoot);

      pubspec.publishTo.setNone();
      expect(pubspec.publishTo.isNone(), isTrue);
      expect(pubspec.document.findTopLevelKey('publish_to').value, 'none');

      await withTempFile((path) async {
        pubspec.saveTo(path);
        expect(readFile(path), '${prefix}publish_to: none\n');
        expect(PubSpec.loadFromPath(path).publishTo.isNone(), isTrue);

        pubspec.publishTo.set('https://new.invalid');
        pubspec.saveTo(path);
        expect(readFile(path), '${prefix}publish_to: https://new.invalid\n');
        expect(
            PubSpec.loadFromPath(path).publishTo.value, 'https://new.invalid');
      });
    });
  }

  final fields = <String,
      ({
    Section Function(PubSpec) section,
    String Function(PubSpec) value,
    void Function(PubSpec, String) set,
  })>{
    'name': (
      section: (p) => p.name,
      value: (p) => p.name.value,
      set: (p, value) => p.name.set(value),
    ),
    'description': (
      section: (p) => p.description,
      value: (p) => p.description.value,
      set: (p, value) => p.description.set(value),
    ),
    'homepage': (
      section: (p) => p.homepage,
      value: (p) => p.homepage.value,
      set: (p, value) => p.homepage.set(value),
    ),
    'repository': (
      section: (p) => p.repository,
      value: (p) => p.repository.url,
      set: (p, value) => p.repository.set(value),
    ),
    'documentation': (
      section: (p) => p.documentation,
      value: (p) => p.documentation.value,
      set: (p, value) => p.documentation.set(value),
    ),
    'issue_tracker': (
      section: (p) => p.issueTracker,
      value: (p) => p.issueTracker.value,
      set: (p, value) => p.issueTracker.set(value),
    ),
  };

  for (final entry in fields.entries) {
    final key = entry.key;
    final field = entry.value;
    for (final hasRoot in [true, false]) {
      test('$key ignores nested decoy (root present: $hasRoot)', () async {
        final prefix = '${key == 'name' ? '' : 'name: demo\n'}'
            'custom:\n  $key: nested\n';
        final pubspec = PubSpec.loadFromString(
            '$prefix${hasRoot ? '$key: original\n' : ''}');

        expect(field.section(pubspec).missing, !hasRoot);
        if (hasRoot || key != 'name') {
          expect(field.value(pubspec), hasRoot ? 'original' : '');
        }
        field.set(pubspec, 'updated');
        expect(field.section(pubspec).missing, isFalse);
        expect(field.value(pubspec), 'updated');
        expect(pubspec.document.findTopLevelKey(key).value, 'updated');

        await withTempFile((path) async {
          pubspec.saveTo(path);
          expect(readFile(path), '$prefix$key: updated\n');
          expect(field.value(PubSpec.loadFromPath(path)), 'updated');
        });
      });
    }
  }

  for (final hasRoot in [true, false]) {
    test('environment ignores nested decoy (root present: $hasRoot)', () async {
      const prefix = 'name: demo\ncustom:\n  environment:\n'
          '    sdk: 1.0.0\n    flutter: 1.0.0\n';
      final pubspec = PubSpec.loadFromString('$prefix'
          '${hasRoot ? 'environment:\n  sdk: 2.0.0\n  flutter: 2.0.0\n' : ''}');

      expect(pubspec.environment.missing, !hasRoot);
      expect(pubspec.environment.sdk, hasRoot ? '2.0.0' : '');
      expect(pubspec.environment.flutter, hasRoot ? '2.0.0' : '');
      pubspec.environment.set(sdk: '3.0.0', flutter: '3.1.0');

      await withTempFile((path) async {
        pubspec.saveTo(path);
        expect(readFile(path),
            '${prefix}environment:\n  sdk: 3.0.0\n  flutter: 3.1.0\n');
        final reloaded = PubSpec.loadFromPath(path);
        expect(reloaded.environment.sdk, '3.0.0');
        expect(reloaded.environment.flutter, '3.1.0');
      });
    });
  }

  test('generic Document lookup still returns the first nested key', () {
    final document = Document.loadFromString(
        'custom:\n  homepage: nested\nhomepage: root\n');

    expect(document.getLineForKey('homepage').value, 'nested');
    expect(document.getLineForRequiredKey('homepage').value, 'nested');
    expect(document.findTopLevelKey('homepage').value, 'root');
  });
}
