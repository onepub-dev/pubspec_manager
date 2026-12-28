import 'dart:io';

import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('read, edit and preserve tag_pattern and version constraint', () {
    const input = '''
name: example
environment:
  sdk: ^3.9.0
dependencies:
  example_git:
    git:
      url: https://example.com/git
      tag_pattern: v{{version}} # retain this comment
      path: packages/example_git
    version: '>=1.0.0 <2.0.0'
  after: ^1.0.0
''';
    final spec = PubSpec.loadFromString(input);
    final git = spec.dependencies['example_git']! as DependencyGit;
    expect(git.tagPattern, 'v{{version}}');
    expect(git.path, 'packages/example_git');
    expect(git.ref, isNull);
    expect(git.versionConstraint, "'>=1.0.0 <2.0.0'");
    expect(spec.toString(), input);

    git.versionConstraint = ' >=1.1.0 <2.0.0 ';
    final changed = spec.toString();
    expect(changed, input.replaceFirst('>=1.0.0 <2.0.0', '>=1.1.0 <2.0.0'));
    final loaded = PubSpec.loadFromString(changed);
    final dependency = loaded.dependencies['example_git']! as DependencyGit;
    expect(dependency.tagPattern, 'v{{version}}');
    expect(dependency.versionConstraint, "'>=1.1.0 <2.0.0'");
    expect(
        _at(loadYaml(changed) as YamlMap, 'dependencies.example_git.version'),
        '>=1.1.0 <2.0.0');
  });

  test('build tagged git dependency, add another dependency and remove it', () {
    final spec = PubSpec(
        name: 'example', environment: EnvironmentBuilder(sdk: '^3.9.0'));
    final git = spec.dependencies.add(DependencyBuilderGit(
        name: 'tagged',
        url: 'https://example.com/git',
        tagPattern: '{{version}}',
        path: 'packages/tagged',
        versionConstraint: '>=1.0.0 <2.0.0')) as DependencyGit;
    expect(git.tagPattern, '{{version}}');
    expect(git.versionConstraint, '>=1.0.0 <2.0.0');
    spec.dependencies.add(
        DependencyBuilderPubHosted(name: 'after', versionConstraint: '^1.0.0'));
    final yaml = loadYaml(spec.toString()) as YamlMap;
    expect(_at(yaml, 'dependencies.tagged.git.tag_pattern'), '{{version}}');
    expect(_at(yaml, 'dependencies.tagged.git.path'), 'packages/tagged');
    expect(_at(yaml, 'dependencies.tagged.version'), '>=1.0.0 <2.0.0');
    expect(_at(yaml, 'dependencies.after'), '^1.0.0');
    final reloaded = PubSpec.loadFromString(spec.toString());
    expect((reloaded.dependencies['tagged']! as DependencyGit).tagPattern,
        '{{version}}');
    expect(reloaded.toString(), spec.toString());
    spec.dependencies.remove('tagged');
    expect(_at(loadYaml(spec.toString()) as YamlMap, 'dependencies'),
        {'after': '^1.0.0'});
  });

  test('tag patterns preserve hashes inside quoted and plain values', () {
    for (final pattern in [
      'v#{{version}}',
      "'v#{{version}}'",
      '"v#{{version}}"',
      r'"v\x23{{version}}"'
    ]) {
      final input = '''
name: example
dependencies:
  tagged:
    git:
      url: https://example.com/git
      tag_pattern: $pattern # actual comment
''';
      final spec = PubSpec.loadFromString(input);
      final git = spec.dependencies['tagged']! as DependencyGit;
      expect(git.tagPattern, 'v#{{version}}');
      expect(spec.toString(), input);
    }
  });

  test('invalid new tag pattern cannot mutate a document', () {
    final spec = PubSpec(name: 'example');
    final original = spec.toString();
    for (final builder in [
      DependencyBuilderGit(
          name: 'bad', url: 'https://example.com/git', tagPattern: 'no-marker'),
      DependencyBuilderGit(
          name: 'bad',
          url: 'https://example.com/git',
          tagPattern: '{{version}}-{{version}}'),
      DependencyBuilderGit(
          name: 'bad',
          url: 'https://example.com/git',
          tagPattern: 'v{{version}}',
          ref: 'main'),
    ]) {
      expect(() => spec.dependencies.add(builder), throwsArgumentError);
      expect(spec.toString(), original);
      expect(spec.dependencies.exists('bad'), isFalse);
    }
  });

  test('version-only and legacy hosted map descriptors are typed and editable',
      () {
    const input = '''
name: example
dependencies:
  default_hosted:
    version: ^1.0.0
  alternate:
    hosted:
      name: alternate # keep package name
      url: https://example.com # keep url comment
    version: ^1.0.0
  default_url:
    hosted:
      name: default_url
    version: any
''';
    final spec = PubSpec.loadFromString(input);
    final defaultHosted =
        spec.dependencies['default_hosted']! as DependencyPubHosted;
    final alternate = spec.dependencies['alternate']! as DependencyAltHosted;
    final defaultUrl = spec.dependencies['default_url']! as DependencyAltHosted;
    expect(defaultHosted.versionConstraint, '^1.0.0');
    expect(alternate.hostedName, 'alternate');
    expect(alternate.hostedUrl, 'https://example.com');
    expect(defaultUrl.hostedName, 'default_url');
    expect(defaultUrl.hostedUrl, isEmpty);
    expect(spec.toString(), input);

    defaultHosted.versionConstraint = '>=2.0.0';
    alternate.hostedUrl = 'https://another.example.com';
    defaultUrl.hostedUrl = 'https://another.example.com';

    spec.devDependencies.add(DependencyBuilderAltHosted(
        name: 'new_hosted',
        hostedUrl: 'https://example.com',
        hostedName: 'new_hosted',
        versionConstraint: '>=3.0.0'));
    spec.devDependencies.add(DependencyBuilderPubHosted(name: 'any_version'));

    final output = spec.toString();
    final yaml = loadYaml(output) as YamlMap;
    expect(_at(yaml, 'dependencies.default_hosted.version'), '>=2.0.0');
    expect(_at(yaml, 'dependencies.alternate.hosted.name'), 'alternate');
    expect(_at(yaml, 'dependencies.alternate.hosted.url'),
        'https://another.example.com');
    expect(_at(yaml, 'dependencies.default_url.hosted.url'),
        'https://another.example.com');
    expect(_at(yaml, 'dev_dependencies.new_hosted.hosted.name'), 'new_hosted');
    expect(_at(yaml, 'dev_dependencies.new_hosted.hosted.url'),
        'https://example.com');
    expect(_at(yaml, 'dev_dependencies.new_hosted.version'), '>=3.0.0');
    expect(_at(yaml, 'dev_dependencies.any_version'), isNull);
    expect(output, contains('# keep package name'));
    expect(output, contains('# keep url comment'));
    expect(PubSpec.loadFromString(output).toString(), output);
  });

  test('outer constraints can be edited for path, SDK and Git descriptors', () {
    final spec = PubSpec(name: 'example');
    final path = spec.dependencies.add(DependencyBuilderPath(
        name: 'local',
        path: '../local',
        versionConstraint: '^1.0.0')) as DependencyPath;
    expect(path.versionConstraint, '^1.0.0');
    final sdk = spec.dependencies
            .add(DependencyBuilderSdk(name: 'flutter', path: 'flutter'))
        as DependencySdk;
    final git = spec.dependencies.add(
            DependencyBuilderGit(name: 'git', url: 'https://example.com/git'))
        as DependencyGit;
    expect(sdk.versionConstraint, 'any');
    expect(git.versionConstraint, 'any');

    path.versionConstraint = '>=1.0.0';
    sdk.versionConstraint = '>=1.0.0';
    git.versionConstraint = '>=1.0.0';
    final yaml = loadYaml(spec.toString()) as YamlMap;
    for (final name in ['local', 'flutter', 'git']) {
      expect(_at(yaml, 'dependencies.$name.version'), '>=1.0.0');
      final loaded = PubSpec.loadFromString(spec.toString());
      expect(
          (loaded.dependencies[name]! as DependencyVersioned).versionConstraint,
          "'>=1.0.0'");
    }
  });

  test('new descriptor properties reject line injection before mutation', () {
    final spec = PubSpec(name: 'sample');
    final path = spec.dependencies
            .add(DependencyBuilderPath(name: 'local', path: '../local'))
        as DependencyPath;
    final sdk = spec.dependencies
            .add(DependencyBuilderSdk(name: 'flutter', path: 'flutter'))
        as DependencySdk;
    final git = spec.dependencies.add(
            DependencyBuilderGit(name: 'git', url: 'https://example.com/git'))
        as DependencyGit;
    final original = spec.toString();

    for (final separator in [
      '\n',
      '\r',
      '\r\n',
      '\u0085',
      '\u2028',
      '\u2029'
    ]) {
      final injected = 'v{{version}}${separator}audit_marker: true';
      for (final builder in [
        DependencyBuilderGit(
            name: 'new_git',
            url: 'https://example.com/git',
            tagPattern: injected),
        DependencyBuilderGit(
            name: 'new_git',
            url: 'https://example.com/git',
            versionConstraint: injected),
        DependencyBuilderPath(
            name: 'new_path', path: '../local', versionConstraint: injected),
        DependencyBuilderSdk(
            name: 'new_sdk', path: 'flutter', versionConstraint: injected),
        DependencyBuilderAltHosted(
            name: 'new_hosted',
            hostedUrl: 'https://example.com',
            hostedName: injected),
      ]) {
        expect(() => spec.devDependencies.add(builder), throwsArgumentError);
        expect(spec.toString(), original);
      }
      for (final dependency in <DependencyVersioned>[path, sdk, git]) {
        expect(
            () => dependency.versionConstraint = injected, throwsArgumentError);
        expect(spec.toString(), original);
      }
    }
  });

  test('actual Dart pub resolves a generated tag_pattern to the matching tag',
      () {
    final fixture = Directory.systemTemp.createTempSync('pubspec_git_');
    try {
      final git = Directory('${fixture.path}/git')..createSync();
      _run('git', ['init', '--quiet'], git);
      final specFile = File('${git.path}/pubspec.yaml');
      for (final version in ['1.0.0', '2.0.0']) {
        specFile.writeAsStringSync('''
name: local_tagged
version: $version
environment:
  sdk: ^3.9.0
''');
        _run('git', ['add', 'pubspec.yaml'], git);
        _run(
            'git',
            [
              '-c',
              'user.name=Test',
              '-c',
              'user.email=test@example.invalid',
              'commit',
              '--quiet',
              '-m',
              version
            ],
            git);
        _run('git', ['tag', 'v$version'], git);
      }
      final consumer = Directory('${fixture.path}/consumer')..createSync();
      final spec = PubSpec(
          name: 'consumer', environment: EnvironmentBuilder(sdk: '^3.9.0'));
      spec.dependencies.add(DependencyBuilderGit(
          name: 'local_tagged',
          url: git.uri.toString(),
          tagPattern: 'v{{version}}',
          versionConstraint: '>=1.0.0 <2.0.0'));
      spec.saveTo('${consumer.path}/pubspec.yaml');
      _run(Platform.resolvedExecutable, ['pub', 'get', '--no-precompile'],
          consumer,
          environment: {
            'PUB_CACHE': '${fixture.path}/cache',
            'DART_SUPPRESS_ANALYTICS': 'true'
          });
      final lock =
          loadYaml(File('${consumer.path}/pubspec.lock').readAsStringSync())
              as YamlMap;
      expect(_at(lock, 'packages.local_tagged.version'), '1.0.0');
    } finally {
      fixture.deleteSync(recursive: true);
    }
  });
}

Object? _at(YamlMap yaml, String path) {
  Object? value = yaml;
  for (final key in path.split('.')) {
    value = (value! as YamlMap)[key];
  }
  return value;
}

void _run(String executable, List<String> args, Directory directory,
    {Map<String, String>? environment}) {
  final result = Process.runSync(executable, args,
      workingDirectory: directory.path, environment: environment);
  expect(result.exitCode, 0,
      reason: '$executable $args\n${result.stdout}\n${result.stderr}');
}
