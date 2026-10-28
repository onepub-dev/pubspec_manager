import 'dart:io' as io;

import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';

import '../util/with_temp_file.dart';

const content = '''
name: pubspec3
version: 0.0.1
description: A simple command-line application created by dcli
environment: 
  sdk: '>=2.19.0 <3.0.0'
dependencies: 
  # comment
  dcli: 2.3.0
  money: 1.0.0

#comment 2
dev_dependencies:

''';
void main() {
  test('comment getter returns text and blank prefix entries', () {
    final pubspec = PubSpec.loadFromString(
        'name: demo\n# first\n\n#second\npublish_to: none\n');
    final comments = pubspec.publishTo.comments;

    expect(comments.comments, ['first', '', 'second']);
    comments.append('added');
    expect(comments.comments, ['first', '', 'second', 'added']);
    expect(() => comments.comments.add('not allowed'), throwsUnsupportedError);
    expect(pubspec.toString(), contains('# added\npublish_to: none'));
  });

  test('nested and adjacent sections retain distinct comment owners', () {
    const yaml = '''
name: ownership
# dependency group
dependencies:
  # first dependency
  first:
# nested path

    path: ../first
  # second dependency
  second: ^1.0.0

# development group
dev_dependencies:
  # test dependency
  test: ^1.0.0
''';
    final document = Document.loadFromString(yaml);
    final dependencies = document.findSectionForKey('dependencies');
    final first = document.findSectionForKey('first');
    final path = document.findSectionForKey('path');
    final second = document.findSectionForKey('second');
    final development = document.findSectionForKey('dev_dependencies');
    final testDependency = document.findSectionForKey('test');

    expect(dependencies.comments.length, 1);
    expect(first.comments.length, 1);
    expect(path.comments.length, 2);
    expect(second.comments.length, 1);
    expect(development.comments.length, 2);
    expect(testDependency.comments.length, 1);
    for (final section in [
      dependencies,
      first,
      path,
      second,
      development,
      testDependency
    ]) {
      for (final line in section.lines.take(section.comments.length)) {
        expect(document.sections[line], same(section));
      }
    }
    // Looking up a section again must not claim an already-owned prefix.
    expect(document.findSectionForKey('path').comments.length, 0);
    expect(document.findSectionForKey('second').comments.length, 0);
    expect(document.lines.map((line) => line.text).join('\n'),
        yaml.substring(0, yaml.length - 1));
  });

  test('inserted comments have owners and removal clears ownership', () {
    final document = Document.loadFromString('''
name: ownership
dependencies:
  first: ^1.0.0
  # second prefix
  second: ^1.0.0
''');
    final first = document.findSectionForKey('first');
    final second = document.findSectionForKey('second');
    first.comments.append('inserted first');
    second.comments.append('inserted second');
    final firstComment = first.lines.first;
    final secondComments = second.lines.take(2).toList();
    expect(document.sections[firstComment], same(first));
    for (final line in secondComments) {
      expect(document.sections[line], same(second));
    }
    expect(document.findSectionForKey('first').comments.length, 0);
    expect(document.findSectionForKey('second').comments.length, 0);
    expect(document.lines.map((line) => line.lineNo),
        orderedEquals(List.generate(document.lines.length, (i) => i + 1)));

    first.comments.removeAt(0);
    second.comments.removeAll();
    expect(document.sections, isEmpty);
    expect(document.lines, isNot(contains(firstComment)));
    for (final line in secondComments) {
      expect(document.lines, isNot(contains(line)));
    }
    first.comments.append('replacement');
    expect(document.sections[first.lines.first], same(first));
  });

  test('large adjacent comment blocks preserve order and round trip', () async {
    // Bounded input, with no machine-dependent stopwatch assertion. The
    // second block exercises lookups against all owners of the first block.
    const blockSize = 2048;
    final firstBlock = List.generate(blockSize, (i) => '  # first $i');
    final secondBlock = List.generate(blockSize, (i) => '  # second $i');
    final yaml = [
      'name: comment_heavy',
      'dependencies:',
      ...firstBlock,
      '  first: ^1.0.0',
      ...secondBlock,
      '  second: ^1.0.0',
      ''
    ].join('\n');
    final pubspec = PubSpec.loadFromString(yaml);
    expect(pubspec.dependencies['first']!.comments.length, blockSize);
    expect(pubspec.dependencies['second']!.comments.length, blockSize);
    final document = pubspec.document;
    expect(document.sections.keys.map((line) => line.text),
        unorderedEquals([...firstBlock, ...secondBlock]));
    final firstOwner = document.sections[document.lines[2]]!;
    final secondOwner = document.sections[document.lines[blockSize + 3]]!;
    expect(firstOwner, isNot(same(secondOwner)));
    expect(firstOwner.lines.take(blockSize).map((line) => line.text),
        orderedEquals(firstBlock));
    expect(secondOwner.lines.take(blockSize).map((line) => line.text),
        orderedEquals(secondBlock));
    await withTempFile((tempFile) async {
      pubspec.saveTo(tempFile);
      expect(await io.File(tempFile).readAsString(), yaml);
    });
  });

  test('dependency append', () {
    const version = '1.5.1';
    final pubspec = PubSpec.loadFromString(content);
    final devDependencies = pubspec.devDependencies
      ..add(
          DependencyBuilderPubHosted(name: 'test', versionConstraint: version));
    expect(devDependencies.exists('test'), isTrue);
    final testDep = devDependencies['test'];
    expect(testDep != null, isTrue);
    expect(testDep!.lineNo, equals(13));
    expect(testDep, isA<DependencyVersioned>());
    expect((testDep as DependencyVersioned).versionConstraint, equals(version));

    final dependencies = pubspec.dependencies
      ..add(DependencyBuilderPubHosted(
          name: 'dcli_core', versionConstraint: version));
    expect(dependencies.exists('dcli_core'), isTrue);
    final dcliCore = dependencies['dcli_core'];
    expect(dcliCore != null, isTrue);
    expect(dcliCore!.lineNo, equals(10));
    expect(dcliCore, isA<DependencyVersioned>());
    expect(
        (dcliCore as DependencyVersioned).versionConstraint, equals(version));
    expect(pubspec.document.lines.length, equals(15));
  });

  test('dependency remove last', () {
    final pubspec = PubSpec.loadFromString(content);
    final dependencies = pubspec.dependencies..remove('money');
    final dcli = dependencies['money'];
    expect(dcli == null, isTrue);
  });

  test('dependency remove first', () {
    final pubspec = PubSpec.loadFromString(content);
    final dependencies = pubspec.dependencies..remove('dcli');
    final dcli = dependencies['dcli'];
    expect(dcli == null, isTrue);
    print(pubspec);
  });

  test('dependency add comment', () {
    final pubspec = PubSpec.loadFromString(content);
    final dependencies = pubspec.dependencies;
    final dcli = dependencies['dcli'];
    dcli!.comments.append('Hellow World for dcli');
    expect(dcli.comments.length, equals(2));
    print(pubspec);
  });

  test('dependency removeAll comments', () {
    final pubspec = PubSpec.loadFromString(content);
    final document = pubspec.document;
    expect(document.lines.length, equals(13));

    final dependencies = pubspec.dependencies;
    final dcli = dependencies['dcli'];
    dcli!.comments.removeAll();
    expect(dcli.comments.length, equals(0));
    expect(document.lines.length, equals(12));
  });

  test('dependency removeAt comments', () {
    final pubspec = PubSpec.loadFromString(content);
    final document = pubspec.document;
    expect(document.lines.length, equals(13));

    final dependencies = pubspec.dependencies;
    final dcli = dependencies['dcli'];
    dcli!.comments.append('Hellow World for dcli');
    dcli.comments.removeAt(0);
    dcli.comments.removeAt(0);
    expect(dcli.comments.length, equals(0));
    expect(document.lines.length, equals(12));
  });

  test('dependency removeAt invalid ', () {
    final pubspec = PubSpec.loadFromString(content);
    final dependencies = pubspec.dependencies;
    final dcli = dependencies['dcli'];

    dcli!.comments.removeAt(0);
    expect(() => dcli.comments.removeAt(0), throwsA(isA<RangeError>()));
  });
  test('dependency removeAll empty list ', () {
    final pubspec = PubSpec.loadFromString(content);
    final document = pubspec.document;

    final dependencies = pubspec.dependencies;
    final dcli = dependencies['dcli'];

    dcli!.comments.removeAll();
    dcli.comments.removeAll();
    expect(dcli.comments.length, equals(0));
    expect(document.lines.length, equals(12));
  });

  test('Issue #17', () {
    const pubspec = '''
environment:
  sdk: ">=3.1.2 <4.0.0"
  flutter: ^3.22.3

dependencies:
  # A comment with leading whitespace works correctly here.
  provider:
    # But a comment with leading whitespace does not get parsed correctly here.
    # path: ../provider
    hosted:
      url: https://pub.dartlang.org
      version: ^6.1.4
  pubspec_manager:
# However, if there's no leading whitespace before the comment, it works fine.
# path: ../pubspec_manager
    hosted:
      url: https://pub.dartlang.org
      version: ^1.0.1
      ''';
    PubSpec.loadFromString(pubspec);
  });

  test('misindented comment attaches to subsequent key', () {
    const pubspec = '''
name: pubspec3
dependencies:
  dcli:
# comment should attach to path despite indent level
    path: ../dcli
''';

    final loaded = PubSpec.loadFromString(pubspec);
    final dep = loaded.dependencies['dcli'];
    expect(dep, isA<DependencyPath>());

    final pathSection = loaded.document.findSectionForKey('path');
    expect(pathSection.comments.length, equals(1));
    expect(pathSection.lines.first.lineType, equals(LineType.comment));
    expect(pathSection.lines.first.text,
        equals('# comment should attach to path despite indent level'));
  });

  test('misindented comment is preserved when writing yaml', () async {
    const pubspec = '''
name: pubspec3
dependencies:
  dcli:
# comment should attach to path despite indent level
    path: ../dcli
''';

    final loaded = PubSpec.loadFromString(pubspec);

    await withTempFile((tempFile) async {
      loaded.saveTo(tempFile);
      final written = await io.File(tempFile).readAsString();
      expect(written, equals(pubspec));
    });
  });
}
