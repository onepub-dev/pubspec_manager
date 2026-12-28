# Pubspec conformance and editing coverage

This review compares the Dart and Flutter manifest formats documented on
28 December 2026 with the parser and public API. Pubspec Manager is a
manifest editor, not the Dart/Flutter resolver; it does not run build hooks
or infer a target SDK's compatibility during an ordinary edit.

## Supported features

| Documented feature | Editing support |
| --- | --- |
| Name, version, description, environment, homepage, repository, issue tracker, documentation, publish destination | Existing APIs; single-line description escaping and quoted scalar predicates corrected. |
| Dependencies, dev dependencies, dependency overrides | Existing source APIs, with mapping-form version-only and hosted name/url descriptors, outer version constraints for Git/path/SDK, and Git `tag_pattern` added. |
| Executables, platforms, funding, false secrets, screenshots, topics, ignored advisories | Existing typed APIs. |
| Workspace paths (Dart 3.6+) and glob patterns (Dart 3.11+) | `workspace` list API; block, inline flow and indentless list formats are tested. Globs are stored, not expanded. |
| Resolution (including an explicit null override) | `resolution` setting with workspace/local/external modes and clear distinction between missing and null. |
| Dart build/link hook settings | `hooks` structured YAML path API for `user_defines` and package options. |
| Flutter assets and transformers, fonts, config, default flavor, deferred components, generate, licenses, module, plugin, shaders, uses-material-design | `flutter` structured YAML path API supports the documented shapes and new nested options without requiring library updates for every future Flutter key. |
| Unknown extension fields | Preserved by the existing line model on supported YAML input; structured edits are constrained to their own field. |

SDK version requirements apply to the **manifest being edited**. The
library itself retains its previous minimum SDK family (Dart 3.0). An
independent Dart 3.0.7 consumer resolves both YAML libraries and exercises
the new APIs. The modern SDK integration tests exercise actual `dart pub
get` with a tagged local Git repository and `dart pub workspace list` for
a glob workspace.

## Examples

```dart
final root = PubSpec(name: 'workspace_root',
    environment: EnvironmentBuilder(sdk: '^3.11.0'));
root.workspace.addAll(['packages/shared', 'packages/*']);
root.save();

final member = PubSpec(name: 'member');
member.environment.sdk = '^3.11.0';
member.resolution.set(WorkspaceResolution.workspace);

member.dependencies.add(DependencyBuilderGit(
  name: 'example',
  url: 'https://example.com/git',
  tagPattern: 'v{{version}}',
  versionConstraint: '^2.0.0',
));

// These fields remain open-ended and use nested paths rather than fixed
// per-version Flutter and hook models.
member.hooks.set(['user_defines', 'package_name', 'enable_experimental'], true);
member.flutter.set(['assets'], [
  'assets/images/',
  {'path': 'assets/desktop_icon.png', 'platforms': ['windows', 'linux']},
]);
member.flutter.set(['config', 'enable-swift-package-manager'], true);
```

`resolution.set(null)` creates an explicit null suitable for an override
file. `resolution.remove()` removes the field instead. Neither operation
changes another package's manifest or invokes pub.

When reading a single-line description, `description.value` returns
decoded text even if it has YAML quotes. Its legacy block accessor still
omits the terminal newline; `description.yamlValue` returns the actual
YAML-decoded text including folded/literal semantics. Existing raw version
constraint getters retain their established representation.

## Known limitations

The original editor is line-based with fixed two-space indentation for
modeled sections; this is not a claim of complete YAML 1.2 editing support.
Arbitrarily indented manifests, complex inline dependency maps, YAML
anchors/aliases, quoted keys, and exact semantic interpretation of every
legacy raw-scalar getter require a further parser-model review. The new
structured APIs use a YAML-aware editor and refuse edits if the line model
cannot represent the result without changing unrelated fields/comments.
For other existing typed list APIs, block syntax remains the supported
editing form; the workspace list API additionally understands flow and
indentless forms. Flutter and hook settings use a typed nested YAML map/list
boundary rather than a separate Flutter schema validator, and actual build
tool validation remains authoritative.

## Sources

- [Dart pubspec fields](https://dart.dev/tools/pub/pubspec)
- [Dart dependency forms and version constraints](https://dart.dev/tools/pub/dependencies)
- [Dart workspaces and glob paths](https://dart.dev/tools/pub/workspaces)
- [Flutter-only manifest fields](https://docs.flutter.dev/tools/pubspec)
- [Pub parser](https://github.com/dart-lang/pub/blob/master/lib/src/pubspec.dart)
- [Git provider parser](https://github.com/dart-lang/pub/blob/master/lib/src/source/git.dart)
