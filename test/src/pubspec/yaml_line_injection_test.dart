import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';

const _populated = '''
name: demo
version: 1.0.0
description: old
homepage: https://example.com
repository: https://example.com
documentation: https://example.com
issue_tracker: https://example.com
publish_to: none
environment:
  sdk: '>=3.0.0 <4.0.0'
  flutter: '>=3.0.0'
funding:
  - https://example.com
false_secrets:
  - /test/secret
topics:
  - dart
ignored_advisories:
  - GHSA-example
screenshots:
  - description: Home
    path: home.png
executables:
  demo: main
dependencies:
  hosted: ^1.0.0
  local:
    path: ../local
  alternate:
    hosted: https://example.com
    version: ^1.0.0
  git_package:
    git: https://example.com/repo.git
''';

void _rejectUnchanged(PubSpec pubspec, void Function() mutate) {
  final before = pubspec.toString();
  final lines =
      pubspec.document.lines.map((line) => (line.lineNo, line.text)).toList();
  expect(mutate, throwsArgumentError);
  expect(pubspec.toString(), before);
  expect(pubspec.document.lines.map((line) => (line.lineNo, line.text)), lines);
}

void main() {
  final mutations = <String, void Function(PubSpec, String)>{
    'name': (p, v) => p.name.set(v),
    'version': (p, v) => p.version.set(v),
    'homepage': (p, v) => p.homepage.set(v),
    'repository': (p, v) => p.repository.set(v),
    'documentation': (p, v) => p.documentation.set(v),
    'issue tracker': (p, v) => p.issueTracker.set(v),
    'publish to': (p, v) => p.publishTo.set(v),
    'comment': (p, v) => p.name.comments.append(v),
    'sdk': (p, v) => p.environment.sdk = v,
    'flutter': (p, v) => p.environment.flutter = v,
    'environment batch': (p, v) => p.environment.set(sdk: '^3.0.0', flutter: v),
    'funding': (p, v) => p.funding.add(v),
    'false secrets': (p, v) => p.falseSecrets.add(v),
    'topics': (p, v) => p.topics.add(v),
    'ignored advisories': (p, v) => p.ignoredAdvisories.add(v),
    'list batch': (p, v) => p.topics.addAll(['valid', v]),
    'screenshot description': (p, v) =>
        p.screenshots.add(description: v, path: 'image.png'),
    'screenshot path': (p, v) =>
        p.screenshots.add(description: 'valid', path: v),
    'executable name': (p, v) => p.executables.add(name: v),
    'executable script': (p, v) => p.executables.add(name: 'tool', script: v),
  };
  final builders = <String, DependencyBuilder Function(String)>{
    'name': (v) => DependencyBuilderPubHosted(name: v),
    'hosted version': (v) =>
        DependencyBuilderPubHosted(name: 'new_dep', versionConstraint: v),
    'alternate url': (v) =>
        DependencyBuilderAltHosted(name: 'new_dep', hostedUrl: v),
    'alternate version': (v) => DependencyBuilderAltHosted(
        name: 'new_dep',
        hostedUrl: 'https://example.com',
        versionConstraint: v),
    'path': (v) => DependencyBuilderPath(name: 'new_dep', path: v),
    'sdk': (v) => DependencyBuilderSdk(name: 'new_dep', path: v),
    'git url': (v) => DependencyBuilderGit(name: 'new_dep', url: v),
    'git ref': (v) => DependencyBuilderGit(
        name: 'new_dep', url: 'https://example.com', ref: v),
    'git path': (v) => DependencyBuilderGit(
        name: 'new_dep', url: 'https://example.com', path: v),
    'comments': (v) =>
        DependencyBuilderPubHosted(name: 'new_dep', comments: ['valid', v]),
  };

  for (final separator in ['\n', '\r', '\r\n', '\u0085', '\u2028', '\u2029']) {
    final label =
        separator.runes.map((rune) => rune.toRadixString(16)).join('-');
    final injected = 'demo${separator}audit_marker: true';
    group('line break $label', () {
      test('initial construction', () {
        expect(() => PubSpec(name: injected), throwsArgumentError);
        expect(() => PubSpec(name: 'demo', version: injected),
            throwsArgumentError);
        expect(
            () => PubSpec(
                name: 'demo', environment: EnvironmentBuilder(sdk: injected)),
            throwsArgumentError);
        expect(
            () => PubSpec(
                name: 'demo',
                environment: EnvironmentBuilder(flutter: injected)),
            throwsArgumentError);
      });
      test('missing name and direct document mutations', () {
        final p = PubSpec.loadFromString('description: existing\n');
        _rejectUnchanged(p, () => p.name.set(injected));
        expect(p.name.missing, isTrue);
        final line = p.document.getLineForKey('description');
        _rejectUnchanged(p, () => line.value = injected);
        _rejectUnchanged(p, () => line.inlineComment = '# $injected');
        expect(line.inlineComment, isNull);
      });
      test('description construction safely indents multiline content', () {
        final p = PubSpec(name: 'demo', description: injected);
        expect(p.toString(),
            contains('description: |\n  demo\n  audit_marker: true'));
        expect(PubSpec.loadFromString(p.toString()).description.value,
            'demo\naudit_marker: true');
        expect(p.document.findTopLevelKey('audit_marker').missing, isTrue);
      });
      for (final populated in [false, true]) {
        for (final entry in mutations.entries) {
          test('${entry.key}, populated=$populated', () {
            final p = populated
                ? PubSpec.loadFromString(_populated)
                : PubSpec(name: 'demo');
            final values = [
              p.homepage.value,
              p.repository.url,
              p.documentation.value,
              p.issueTracker.value,
              p.publishTo.value
            ];
            final missing = [
              p.topics.missing,
              p.screenshots.missing,
              p.executables.missing,
              p.environment.missing
            ];
            final commentCount = p.name.comments.length;
            _rejectUnchanged(p, () => entry.value(p, injected));
            expect([
              p.homepage.value,
              p.repository.url,
              p.documentation.value,
              p.issueTracker.value,
              p.publishTo.value
            ], values);
            expect([
              p.topics.missing,
              p.screenshots.missing,
              p.executables.missing,
              p.environment.missing
            ], missing);
            expect(p.name.comments.length, commentCount);
          });
        }
        for (final entry in builders.entries) {
          test('dependency ${entry.key}, populated=$populated', () {
            final p = populated
                ? PubSpec.loadFromString(_populated)
                : PubSpec(name: 'demo');
            final count = p.dependencies.length;
            _rejectUnchanged(
                p, () => p.dependencies.add(entry.value(injected)));
            expect(p.dependencies.length, count);
          });
        }
      }
      test('cached dependency and executable setters', () {
        final p = PubSpec.loadFromString(_populated);
        final local = p.dependencies['local']! as DependencyPath;
        final hosted = p.dependencies['hosted']! as DependencyPubHosted;
        final alternate = p.dependencies['alternate']! as DependencyAltHosted;
        final git = p.dependencies['git_package']! as DependencyGit;
        final executable = p.executables['demo']!;
        final setters = <void Function()>[
          () => local.name = injected,
          () => local.path = injected,
          () => hosted.name = injected,
          () => hosted.versionConstraint = injected,
          () => alternate.name = injected,
          () => alternate.hostedUrl = injected,
          () => alternate.versionConstraint = injected,
          () => git.name = injected,
          () => executable.name = injected,
          () => executable.script = injected,
        ];
        for (final setter in setters) {
          _rejectUnchanged(p, setter);
        }
        expect(local.name, 'local');
        expect(local.path, '../local');
        expect(hosted.name, 'hosted');
        expect(hosted.versionConstraint, '^1.0.0');
        expect(alternate.name, 'alternate');
        expect(alternate.hostedUrl, 'https://example.com');
        expect(alternate.versionConstraint, '^1.0.0');
        expect(git.name, 'git_package');
        expect(executable.name, 'demo');
        expect(executable.script, 'main');
      });
      test('description safely indents multiline content', () {
        for (final p in [
          PubSpec(name: 'demo'),
          PubSpec.loadFromString(_populated),
          PubSpec(name: 'demo', description: injected)
        ]) {
          p.description.set(injected);
          expect(p.toString(),
              contains('description: |\n  demo\n  audit_marker: true'));
          expect(PubSpec.loadFromString(p.toString()).description.value,
              'demo\naudit_marker: true');
          expect(p.document.findTopLevelKey('audit_marker').missing, isTrue);
        }
      });
    });
  }

  test('quoted YAML and ordinary comments remain unchanged', () {
    final p = PubSpec(name: "'demo'")
      ..homepage.set('"https://example.com/a:b"')
      ..topics.add(r'"hello\nworld"')
      ..name.comments.append('note: # still a comment')
      ..description.set('first\nsecond');
    p.dependencies.add(DependencyBuilderPubHosted(
        name: 'package', versionConstraint: "'^1.0.0'"));
    expect(p.toString(), contains("name: 'demo'"));
    expect(p.toString(), contains('homepage: "https://example.com/a:b"'));
    expect(p.toString(), contains(r'  - "hello\nworld"'));
    expect(p.toString(), contains('# note: # still a comment'));
    expect(p.toString(), contains("  package: '^1.0.0'"));
    expect(p.description.value, 'first\nsecond');
  });
}
