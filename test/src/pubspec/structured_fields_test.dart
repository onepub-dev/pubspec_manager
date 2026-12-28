import 'dart:io';

import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('workspace paths and globs from a block list and edits', () {
    const content = '''
name: root
publish_to: none
environment:
  sdk: ^3.11.0
workspace: # group
  - packages/shared # keep
  - 'packages/*'
# keep for dependencies
dependencies:
  package: ^1.0.0
''';
    final spec = PubSpec.loadFromString(content);
    expect(spec.workspace.list, ['packages/shared', 'packages/*']);
    expect(spec.toString(), content);
    final dependency = spec.dependencies['package']! as DependencyVersioned;
    spec.workspace.add('more/*');
    expect(spec.workspace.list, ['packages/shared', 'packages/*', 'more/*']);
    expect(spec.toString(), contains('packages/shared # keep'));
    expect(spec.toString(), contains('# keep for dependencies\ndependencies:'));
    spec.workspace.remove('packages/*');
    dependency.versionConstraint = '>=2.0.0';
    final edited = spec.toString();
    expect((loadYaml(edited) as YamlMap)['workspace'],
        ['packages/shared', 'more/*']);
    expect(spec.dependencies['package'], same(dependency));
    expect(edited, contains("package: '>=2.0.0'"));
    expect(PubSpec.loadFromString(edited).toString(), edited);
  });

  test('flow and indentless workspace forms can be edited', () {
    for (final content in [
      'name: root\nworkspace: [a, "b/*"] # group\nversion: 1.0.0\n',
      'name: root\nworkspace:\n- a\n- "b/*"\nversion: 1.0.0\n',
    ]) {
      final spec = PubSpec.loadFromString(content);
      expect(spec.toString(), content);
      expect(spec.workspace.list, ['a', 'b/*']);
      spec.workspace.add('c');
      expect(spec.workspace.list, ['a', 'b/*', 'c']);
      spec.workspace.removeAt(1);
      expect(spec.workspace.list, ['a', 'c']);
      expect(spec.version.value, '1.0.0');
      expect((loadYaml(spec.toString()) as YamlMap)['workspace'], ['a', 'c']);
      spec.workspace.removeAll();
      expect(spec.workspace.list, isEmpty);
      expect((loadYaml(spec.toString()) as YamlMap)['workspace'], isEmpty);
    }
  });

  test('workspace validates all paths before changing anything', () {
    final spec = PubSpec(name: 'root');
    final original = spec.toString();
    for (final path in [
      '.',
      '../outside',
      '/absolute',
      r'C:\absolute',
      r'..\outside',
      'nested/../../outside',
      'a\nb',
      ''
    ]) {
      expect(() => spec.workspace.addAll(['valid', path]), throwsArgumentError);
      expect(spec.toString(), original);
    }
    spec.workspace.addAll(['packages/shared', 'packages/*']);
    expect(spec.workspace.list, ['packages/shared', 'packages/*']);
  });

  test('resolution distinguishes absent, explicit null and workspace', () {
    final spec = PubSpec(name: 'member');
    expect(spec.resolution.missing, isTrue);
    expect(spec.resolution.value, isNull);
    spec.resolution.set(WorkspaceResolution.workspace);
    expect(spec.resolution.value, WorkspaceResolution.workspace);
    expect(spec.resolution.missing, isFalse);
    expect(spec.toString(), contains('resolution: workspace'));
    spec.resolution.set(null);
    expect(spec.resolution.value, isNull);
    expect(spec.resolution.missing, isFalse);
    expect((loadYaml(spec.toString()) as YamlMap).containsKey('resolution'),
        isTrue);
    final reloaded = PubSpec.loadFromString(spec.toString());
    expect(reloaded.resolution.missing, isFalse);
    reloaded.resolution.remove();
    expect(reloaded.resolution.missing, isTrue);
  });

  test('Flutter and hooks structured edit keeps other fields and comments', () {
    const content = '''
name: example
environment:
  sdk: ^3.11.0
flutter:
  uses-material-design: true # retain material comment
  assets:
    - assets/images/
    - path: assets/web_worker.js
      platforms: [web]
  fonts:
    - family: ExampleFont
      fonts:
        - asset: fonts/example.ttf
          weight: 700
  plugin:
    platforms:
      android:
        package: dev.example
        pluginClass: ExamplePlugin
  future-option: 42 # preserve
hooks:
  user_defines:
    some_package:
      enable_experimental: false # keep hook comment
      custom_list: [a, b]
# keep before dependencies
dependencies:
  flutter:
    sdk: flutter
x-extension:
  nested:
    unknown: true
''';
    final spec = PubSpec.loadFromString(content);
    expect(spec.toString(), content);
    expect(spec.flutter.get(['assets', 1, 'platforms', 0]), 'web');
    expect(
        spec.hooks.get(['user_defines', 'some_package', 'enable_experimental']),
        false);

    final flutter = spec.flutter;
    final hooks = spec.hooks;
    flutter
      ..set(['uses-material-design'], false)
      ..set(['config', 'enable-swift-package-manager'], true)
      ..set(['assets', 1, 'platforms'], ['web', 'windows']);
    hooks
      ..set(['user_defines', 'some_package', 'enable_experimental'], true)
      ..set(['user_defines', 'another_package', 'custom_option'],
          {'key': 'value # literal'})
      ..remove(['user_defines', 'some_package', 'custom_list']);
    expect(flutter.get(['future-option']), 42);
    expect(
        hooks.get(['user_defines', 'another_package', 'custom_option', 'key']),
        'value # literal');
    expect(flutter.get(['config', 'enable-swift-package-manager']), true);
    expect(hooks.get(['user_defines', 'some_package', 'custom_list']), isNull);
    final rendered = spec.toString();
    expect(rendered, contains('# retain material comment'));
    expect(rendered, contains('# keep hook comment'));
    expect(rendered, contains('future-option: 42 # preserve'));
    expect(rendered, contains('# keep before dependencies\ndependencies:'));
    expect(rendered, contains('x-extension:\n  nested:\n    unknown: true'));
    expect(rendered, contains('pluginClass: ExamplePlugin'));
    expect(PubSpec.loadFromString(rendered).toString(), rendered);
  });

  test('construct structured config and reject injection atomically', () {
    final spec = PubSpec(name: 'example');
    expect(spec.hooks.missing, isTrue);
    expect(spec.flutter.missing, isTrue);
    spec.hooks.set(['user_defines', 'test_package', 'feature'], true);
    spec.flutter.set(['assets'], ['images/a.png', 'images/b.png']);
    spec.flutter.set(['config', 'cli-animations'], false);
    expect(spec.hooks.get(['user_defines', 'test_package', 'feature']), true);
    expect(spec.flutter.get(['assets', 1]), 'images/b.png');
    final before = spec.toString();
    expect(() => spec.hooks.set(['bad\nkey'], true), throwsArgumentError);
    expect(() => spec.flutter.set(['assets'], ['valid', 'bad\nvalue']),
        throwsArgumentError);
    expect(spec.toString(), before);
  });

  test('unrelated edits preserve root flow globs and member resolution', () {
    const sources = [
      '''
name: root
environment:
  sdk: ^3.11.0
workspace: [packages/*] # keep glob
unknown_field:
  future: true
''',
      '''
name: member
environment:
  sdk: ^3.11.0
resolution: workspace # keep resolution
unknown_field:
  future: true
''',
    ];
    for (final source in sources) {
      final p = PubSpec.loadFromString(source)..version.set('1.2.3');
      final updated = p.toString();
      final root = loadYaml(updated) as YamlMap;
      final original = loadYaml(source) as YamlMap;
      expect(root['workspace'], original['workspace']);
      expect(root['resolution'], original['resolution']);
      expect(root['unknown_field'], original['unknown_field']);
      expect(updated, contains(source));
      expect(PubSpec.loadFromString(updated).toString(), updated);
    }
  });

  test('empty override files support explicit null without adding a name', () {
    final directory = Directory.systemTemp.createTempSync('pubspec_override_');
    try {
      final file = File('${directory.path}/pubspec_overrides.yaml')
        ..writeAsStringSync('# Keep this comment\n');
      final spec = PubSpec.loadFromPath(file.path);
      expect(spec.resolution.missing, isTrue);
      spec.resolution.set(null);
      spec.workspace.add('packages/*');
      spec.save();
      final written = file.readAsStringSync();
      expect(written, contains('# Keep this comment'));
      final yaml = loadYaml(written) as YamlMap;
      expect(yaml.containsKey('name'), isFalse);
      expect(yaml.containsKey('resolution'), isTrue);
      expect(yaml['resolution'], isNull);
      expect(yaml['workspace'], ['packages/*']);
      final loaded = PubSpec.loadFromPath(file.path);
      expect(loaded.resolution.missing, isFalse);
      expect(loaded.workspace.list, ['packages/*']);
    } finally {
      directory.deleteSync(recursive: true);
    }
  });

  test('actual Dart pub recognises workspace glob and explicit resolution', () {
    final temp = Directory.systemTemp.createTempSync('pubspec_workspace_');
    try {
      final root = PubSpec(
          name: 'workspace_root',
          environment: EnvironmentBuilder(sdk: '^3.11.0'));
      root.publishTo.setNone();
      root.workspace.add('packages/*');
      root.saveTo('${temp.path}/pubspec.yaml');
      final member = Directory('${temp.path}/packages/member')
        ..createSync(recursive: true);
      final child = PubSpec(
          name: 'member', environment: EnvironmentBuilder(sdk: '^3.11.0'));
      child.resolution.set(WorkspaceResolution.workspace);
      child.saveTo('${member.path}/pubspec.yaml');
      final result = Process.runSync(
          Platform.resolvedExecutable, ['pub', 'workspace', 'list'],
          workingDirectory: temp.path,
          environment: {
            'PUB_CACHE': '${temp.path}/cache',
            'DART_SUPPRESS_ANALYTICS': 'true'
          });
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(result.stdout as String, contains('workspace_root'));
      expect(result.stdout as String, contains('member'));
    } finally {
      temp.deleteSync(recursive: true);
    }
  });
}
