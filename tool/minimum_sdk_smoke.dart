import 'package:pubspec_manager/pubspec_manager.dart';

/// Runs from a standalone consumer with only the package's runtime
/// dependencies. The development lints use a newer Dart SDK than the package.
void main() {
  final spec = PubSpec(name: 'root');
  spec.workspace.add('packages/*');
  spec.resolution.set(WorkspaceResolution.workspace);
  spec.hooks.set(['user_defines', 'example', 'feature'], true);
  spec.flutter.set(['assets'], ['images/a.png']);
  final reloaded = PubSpec.loadFromString(spec.toString());
  if (reloaded.workspace.list.single != 'packages/*' ||
      reloaded.resolution.value != WorkspaceResolution.workspace ||
      reloaded.hooks.get(['user_defines', 'example', 'feature']) != true ||
      reloaded.flutter.get(['assets', 0]) != 'images/a.png') {
    throw StateError('Minimum SDK consumer smoke test failed.');
  }
  print('Minimum SDK consumer passed.');
}
