part of 'internal_parts.dart';

/// A document-backed controller for pub workspace paths (Dart >=3.6).
/// Glob expressions are stored literally; Dart pub expands them at resolution
/// time (Dart >=3.11). This does not resolve or modify other package files.
class WorkspaceSection {
  final PubSpec _pubspec;

  WorkspaceSection._(this._pubspec);

  bool get missing => !_rootYaml(_pubspec).containsKey('workspace');

  List<String> get list {
    final value = _rootYaml(_pubspec)['workspace'];
    if (value == null) {
      return const [];
    }
    if (value is! YamlList || value.any((entry) => entry is! String)) {
      throw PubSpecException.global('Workspace must be a list of strings.');
    }
    return List.unmodifiable(value.cast<String>());
  }

  int get length => list.length;

  bool exists(String path) => list.contains(path);

  WorkspaceSection add(String path) => addAll([path]);

  WorkspaceSection addAll(List<String> paths) {
    paths.forEach(_validateWorkspacePath);
    if (paths.isEmpty) {
      return this;
    }
    // Validate the existing list before making even a local edit.
    final existing = list;
    _editStructuredField(_pubspec, 'workspace', (editor) {
      if (existing.isEmpty &&
          _asRootMap(editor.toString())['workspace'] == null) {
        editor.update(['workspace'], paths);
      } else {
        for (final path in paths) {
          editor.appendToList(['workspace'], path);
        }
      }
    });
    return this;
  }

  void remove(String path) {
    final index = list.indexOf(path);
    if (index < 0) {
      throw NotFoundException('$path not found in the workspace.');
    }
    removeAt(index);
  }

  void removeAt(int index) {
    RangeError.checkValidIndex(index, list);
    _editStructuredField(
      _pubspec,
      'workspace',
      (editor) => editor.remove(['workspace', index]),
    );
  }

  void removeAll() {
    if (list.isEmpty) {
      return;
    }
    _editStructuredField(
      _pubspec,
      'workspace',
      (editor) => editor.update(['workspace'], []),
    );
  }
}

/// Explicit Dart resolution modes. An absent/null resolution means the pub
/// default. The available modes are interpreted by the installed SDK.
enum WorkspaceResolution { workspace, local, external }

/// Top-level resolution setting. A present null resets a workspace resolution
/// when writing a pubspec_overrides.yaml; removing the field is different.
class ResolutionSetting {
  final PubSpec _pubspec;

  ResolutionSetting._(this._pubspec);

  bool get missing => !_rootYaml(_pubspec).containsKey('resolution');

  WorkspaceResolution? get value {
    final value = _rootYaml(_pubspec)['resolution'];
    if (value == null) {
      return null;
    }
    for (final resolution in WorkspaceResolution.values) {
      if (resolution.name == value) {
        return resolution;
      }
    }
    throw PubSpecException.global('Unknown resolution mode: $value');
  }

  ResolutionSetting set(WorkspaceResolution? resolution) {
    _editStructuredField(
      _pubspec,
      'resolution',
      (editor) => editor.update(['resolution'], resolution?.name),
    );
    return this;
  }

  void remove() {
    if (!missing) {
      _editStructuredField(
        _pubspec,
        'resolution',
        (editor) => editor.remove(['resolution']),
      );
    }
  }
}

/// Access an extensible YAML mapping, such as Flutter options or native hooks.
/// Nested paths contain string map keys or integer list indexes, and reads
/// return immutable YAML values. Edits are local to this section and preserve
/// untouched document lines. No hooks, Flutter tools or other commands run.
class StructuredConfigSection {
  final PubSpec _pubspec;
  final String keyName;

  StructuredConfigSection._(this._pubspec, this.keyName);

  bool get missing => !_rootYaml(_pubspec).containsKey(keyName);

  Map<Object?, Object?> get value {
    final value = _rootYaml(_pubspec)[keyName];
    if (value == null) {
      return const {};
    }
    if (value is! YamlMap) {
      throw PubSpecException.global('$keyName must be a YAML mapping.');
    }
    return Map.unmodifiable(value);
  }

  Object? get(List<Object> path) {
    _validateStructuredPath(path);
    return _yamlAt(_rootYaml(_pubspec), [keyName, ...path]);
  }

  /// Set a nested value. Missing map parents are created automatically; list
  /// indexes must refer to existing elements. Use a list value to set a list.
  StructuredConfigSection set(List<Object> path, Object? value) {
    _validateStructuredPath(path);
    _validateStructuredValue(value);
    if (path.isEmpty) {
      throw ArgumentError('Provide a nested path inside $keyName.');
    }
    final completePath = <Object>[keyName, ...path];
    _editStructuredField(_pubspec, keyName, (editor) {
      for (var i = 1; i < completePath.length; i++) {
        final prefix = completePath.take(i).toList();
        final map = _asRootMap(editor.toString());
        if (_yamlAt(map, prefix) == null) {
          var nested = value;
          for (var j = completePath.length - 1; j >= i; j--) {
            final part = completePath[j];
            if (part is! String) {
              throw ArgumentError(
                  'Cannot create an implicit list for $prefix.');
            }
            nested = <String, Object?>{part: nested};
          }
          editor.update(prefix, nested);
          return;
        }
      }
      editor.update(completePath, value);
    });
    return this;
  }

  /// Remove the nested node. The rest of the mapping is not reserialized.
  void remove(List<Object> path) {
    _validateStructuredPath(path);
    if (path.isEmpty) {
      throw ArgumentError('Provide a nested path inside $keyName.');
    }
    _editStructuredField(
      _pubspec,
      keyName,
      (editor) => editor.remove([keyName, ...path]),
    );
  }
}

YamlMap _rootYaml(PubSpec pubspec) => _asRootMap(pubspec.toString());

YamlMap _asRootMap(String content) {
  final value = loadYaml(content);
  if (value == null) {
    return YamlMap.wrap(<String, Object?>{});
  }
  if (value is! YamlMap) {
    throw PubSpecException.global('Pubspec must contain a YAML mapping.');
  }
  return value;
}

Object? _yamlAt(Object? value, List<Object> path) {
  for (final part in path) {
    if (value is Map<Object?, Object?> && part is String) {
      value = value[part];
    } else if (value is List<Object?> &&
        part is int &&
        part >= 0 &&
        part < value.length) {
      value = value[part];
    } else {
      return null;
    }
  }
  return value;
}

void _validateWorkspacePath(String path) {
  _validateSingleLine(path);
  final normalised = posix.normalize(path);
  if (path.isEmpty ||
      posix.isAbsolute(path) ||
      windows.isAbsolute(path) ||
      normalised == '.' ||
      normalised == '..' ||
      normalised.startsWith('../') ||
      windows.normalize(path) == '.' ||
      windows.normalize(path) == '..' ||
      windows.normalize(path).startsWith(r'..\')) {
    throw ArgumentError('Workspace members must be relative subdirectories.');
  }
}

void _validateStructuredPath(List<Object> path) {
  for (final part in path) {
    if (part is String) {
      _validateSingleLine(part);
    } else if (part is! int || part < 0) {
      throw ArgumentError('YAML path elements must be strings or indexes.');
    }
  }
}

void _validateStructuredValue(Object? value) {
  if (value is String) {
    _validateSingleLine(value);
  } else if (value is List<Object?>) {
    value.forEach(_validateStructuredValue);
  } else if (value is Map<Object?, Object?>) {
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw ArgumentError('YAML configuration map keys must be strings.');
      }
      _validateSingleLine(entry.key! as String);
      _validateStructuredValue(entry.value);
    }
  } else if (value != null && value is! num && value is! bool) {
    throw ArgumentError('YAML configuration values must be scalar or nested.');
  }
}

List<String> _documentLines(String rendered) {
  final lines = rendered.split('\n');
  if (lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }
  return lines;
}

/// Patch only the affected source lines of a structured top-level field. This
/// retains existing Line identity (and API handles) elsewhere in the document.
/// Reject an edit rather than silently discarding owned comments, touching
/// other fields or accepting output that the line model would change.
void _editStructuredField(
  PubSpec pubspec,
  String key,
  void Function(YamlEditor) update,
) {
  final before = pubspec.toString();
  final root = _asRootMap(before);
  // An empty override file may have no mapping yet. Seed the requested
  // null field locally, preserving any existing leading comments.
  final editor =
      YamlEditor(loadYaml(before) == null ? '$before$key:\n' : before);
  update(editor);
  final originalLines = _documentLines(before);
  final replacementLines = _documentLines(editor.toString());
  final document = pubspec.document;
  if (originalLines.length != document._lines.length) {
    throw StateError('Rendered document line count differs from its model.');
  }

  var start = 0;
  while (start < originalLines.length &&
      start < replacementLines.length &&
      originalLines[start] == replacementLines[start]) {
    start++;
  }
  var oldEnd = originalLines.length;
  var newEnd = replacementLines.length;
  while (oldEnd > start &&
      newEnd > start &&
      originalLines[oldEnd - 1] == replacementLines[newEnd - 1]) {
    oldEnd--;
    newEnd--;
  }
  // yaml_edit's removal can consume the standalone comment immediately
  // following the removed node. Keep boundary comments and their original
  // Line identities because they may belong to a different section.
  if (newEnd == start && start < oldEnd) {
    final removedIndent = document._lines[start].indent;
    while (oldEnd > start) {
      final line = document._lines[oldEnd - 1];
      final isBoundary = (line.lineType == LineType.comment ||
              line.lineType == LineType.blank) &&
          (line.indent <= removedIndent || document.sections.containsKey(line));
      if (!isBoundary) {
        break;
      }
      oldEnd--;
    }
  }
  if (start == oldEnd && start == newEnd) {
    return;
  }

  if (oldEnd > start) {
    YamlNode? keyNode;
    for (final node in root.nodes.keys.whereType<YamlNode>()) {
      if (node.value == key) {
        keyNode = node;
        break;
      }
    }
    final valueNode = root.nodes[key];
    if (keyNode == null || valueNode == null) {
      throw StateError('Structured edit would change another field.');
    }
    final span = valueNode.span.end;
    final end = span.line + (span.column == 0 ? 0 : 1);
    if (start < keyNode.span.start.line || oldEnd > end) {
      throw StateError('Structured edit would change another field.');
    }
  }

  final replaced = document._lines.sublist(start, oldEnd);
  if (replaced.any(document.sections.containsKey)) {
    throw StateError('Structured edit would remove an owned comment.');
  }

  // Construct and validate all new lines before mutating the document.
  final inserted = <LineImpl>[];
  for (var i = start; i < newEnd; i++) {
    final line = LineImpl.forInsertion(document, replacementLines[i]);
    if (line.render() != replacementLines[i]) {
      throw StateError('Structured edit cannot preserve the requested YAML.');
    }
    inserted.add(line);
  }

  document._lines.replaceRange(start, oldEnd, inserted);
  document
    .._reindex()
    .._validate();
}
