import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart';
import 'package:pubspec_manager/pubspec_manager.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late String filename;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('pubspec_path_');
    filename = '${basename(temp.path)}.yaml';
  });

  tearDown(() {
    temp.deleteSync(recursive: true);
  });

  test('loadFromPath reports a missing bare relative filename', () async {
    expect(await _loadBounded(filename, fromPath: true),
        _notFoundAt(join('.', filename)));
  });

  test('loadFromPath reports a missing nested relative path', () async {
    final path = join(relative(temp.path), 'missing', filename);
    expect(await _loadBounded(path, fromPath: true), _notFoundAt(path));
  });

  test('search terminates when starting at the filesystem root', () async {
    final root = context.rootPrefix(absolute(temp.path));
    final path = join(root, filename);
    expect(await _loadBounded(path), _notFoundAt(path));
  });

  for (final useRelative in [true, false]) {
    final pathKind = useRelative ? 'relative' : 'absolute';

    test('$pathKind search finds the nearest ancestor', () async {
      File(join(temp.path, filename)).writeAsStringSync('name: outer\n');
      final nearest = Directory(join(temp.path, 'nearest'))..createSync();
      final expectedPath = join(nearest.path, filename);
      File(expectedPath).writeAsStringSync('name: nearest\n');
      final child = Directory(join(nearest.path, 'child', 'leaf'))
        ..createSync(recursive: true);
      final directory = useRelative ? relative(child.path) : child.path;

      expect(await _loadBounded(join(directory, filename), fromPath: true),
          ['nearest', normalize(absolute(expectedPath))]);
    });

    test('$pathKind search reports the original path when absent', () async {
      final directory = useRelative ? relative(temp.path) : temp.path;
      final path = join(directory, filename);
      expect(await _loadBounded(path), _notFoundAt(path));
    });
  }

  test('search false does not load an ancestor', () async {
    File(join(temp.path, filename)).writeAsStringSync('name: ancestor\n');
    final child = Directory(join(temp.path, 'child'))..createSync();
    final path = join(relative(child.path), filename);

    expect(await _loadBounded(path, search: false), _notFoundAt(path));
  });

  for (final search in [true, false]) {
    test('an exact relative hit retains its path with search $search',
        () async {
      final path = join(relative(temp.path), filename);
      File(path).writeAsStringSync('name: exact\n');

      expect(await _loadBounded(path, search: search), ['exact', path]);
    });
  }
}

Matcher _notFoundAt(String path) => isA<NotFoundException>()
    .having((error) => error.message, 'requested path', path);

// A test timeout cannot interrupt the synchronous filesystem search. Run it in
// an isolate that we can kill so regressions fail instead of hanging the suite.
Future<Object?> _loadBounded(String path,
    {bool search = true, bool fromPath = false}) async {
  final results = ReceivePort();
  final isolate = await Isolate.spawn(
      _loadInIsolate, (results.sendPort, path, search, fromPath));

  try {
    return await results.first.timeout(const Duration(seconds: 5));
  } finally {
    isolate.kill(priority: Isolate.immediate);
    results.close();
  }
}

void _loadInIsolate((SendPort, String, bool, bool) request) {
  final (port, path, search, fromPath) = request;
  try {
    final pubspec = fromPath
        ? PubSpec.loadFromPath(path)
        : PubSpec.load(
            directory: dirname(path), filename: basename(path), search: search);
    port.send([pubspec.name.value, pubspec.loadedFrom]);
  } on Object catch (error) {
    port.send(error);
  }
}
