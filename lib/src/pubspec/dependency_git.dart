part of 'internal_parts.dart';

/// A dependency that is hosted in a git repository
class DependencyGit extends Dependency implements DependencyVersioned {
  @override
  final SectionImpl _section;

  late final _nestedVersion = _NestedDependencyVersion(_section);

  String _name;

  /// The parent dependency key
  final Dependencies _dependencies;

  final _GitDetails _details;

  final LineImpl _line;

  /// For future use - maybe
  // ignore: unused_field
  final LineImpl _gitLine;

  static const keyName = 'git';

  /// Load the git dependency from the [Document]  starting
  /// from [_line].
  DependencyGit._(this._dependencies, this._line, this._gitLine, this._section,
      this._name, this._details)
      : super._();

  factory DependencyGit._fromLine(Dependencies dependencies, LineImpl line) {
    final gitLine = line.findRequiredKeyChild(keyName);
    return DependencyGit._(
        dependencies,
        line,
        gitLine,
        SectionImpl.fromLine(line),
        line.key,
        _GitDetails.fromLine(gitLine, line.key));
  }

  /// Create a Git dependency and insert it into the document
  factory DependencyGit._insertAfter(Dependencies dependencies, PubSpec pubspec,
      Line lineBefore, DependencyBuilderGit dependency) {
    final url = dependency.url;
    final isSimple = dependency.isSimple;
    final directUrl = isSimple ? ' $url' : '';

    final line =
        LineImpl.forInsertion(pubspec.document, '  ${dependency.name}:');
    pubspec.document.insertAfter(line, lineBefore);

    final details = _GitDetails(dependency);

    final gitLine =
        LineImpl.forInsertion(pubspec.document, '    $keyName:$directUrl');
    pubspec.document.insertAfter(gitLine, line);

    final lastGitLine =
        isSimple ? gitLine : details._attach(pubspec.document, gitLine);
    if (dependency.versionConstraint != null) {
      pubspec.document.insertAfter(
          LineImpl.forInsertion(pubspec.document,
              '${line.childIndent}version: ${dependency.versionConstraint}'),
          lastGitLine);
    }
    final section = SectionImpl.fromLine(line);
    return DependencyGit._(
        dependencies, line, gitLine, section, dependency.name, details);
  }

  @override
  String get name => _name;

  set name(String name) {
    _validateSingleLine(name);
    _name = name;
    _line.key = name;
  }

  String get url => _details.url;

  String? get ref => _details.ref;

  String? get path => _details.path;

  /// Git tag pattern used for version solving, if set.
  String? get tagPattern => _details.tagPattern;

  @override
  String get versionConstraint => _nestedVersion.value;

  @override
  set versionConstraint(String version) => _nestedVersion.value = version;

  /// List of comments associated with the
  /// dependency.
  @override
  Comments get comments => _section.comments;

  /// The line number within the pubspec.yaml
  /// where this dependency is located.
  @override
  int get lineNo => _section.headerLine.lineNo;

  @override
  Dependency add(DependencyBuilder dependency) {
    _dependencies.add(dependency);
    return this;
  }
}

/// Validate the new tag pattern before mutating a document.
void _validateGitTagPattern(String? ref, String? tagPattern) {
  if (tagPattern == null) {
    return;
  }
  if (ref != null) {
    throw ArgumentError('Git ref and tagPattern are mutually exclusive.');
  }
  if (tagPattern.split('{{version}}').length != 2) {
    throw ArgumentError('Git tagPattern must contain one {{version}} marker.');
  }
}

/// Holds the details of a git dependency.
class _GitDetails {
  final String url;
  final String? ref;
  final String? path;
  final String? tagPattern;

  factory _GitDetails(DependencyBuilderGit dependency) => _GitDetails._(
        dependency.url,
        dependency.ref,
        dependency.path,
        dependency.tagPattern,
      );

  _GitDetails._(this.url, this.ref, this.path, this.tagPattern);

  /// Load the git details associated with the git dependency at [line].
  factory _GitDetails.fromLine(LineImpl line, String name) {
    final urlLine = line.findKeyChild('url');
    final refLine = line.findKeyChild('ref');
    final pathLine = line.findKeyChild('path');
    final tagPatternLine = line.findKeyChild('tag_pattern');

    final path = !pathLine.missing ? pathLine.value : null;
    final ref = !refLine.missing ? refLine.value : null;
    final tagPattern =
        tagPatternLine.missing ? null : _readTagPattern(tagPatternLine.value);
    var url = !urlLine.missing ? urlLine.value : null;

    if (Strings.isNotBlank(line.value) && Strings.isNotBlank(url)) {
      throw PubSpecException(line,
          '''The git dependency for '$name' has the url specified twice. ''');
    }

    url ??= line.value;
    if (Strings.isBlank(url)) {
      throw PubSpecException(line,
          '''The git dependency for '$name' requires a value or a 'url' key.''');
    }

    return _GitDetails._(url, ref, path, tagPattern);
  }

  /// Decode the quoting we emit for patterns beginning with YAML indicators.
  /// Existing ordinary quoted patterns are also supported.
  static String _readTagPattern(String raw) {
    if (raw.length >= 2 && raw.startsWith("'") && raw.endsWith("'")) {
      return raw.substring(1, raw.length - 1).replaceAll("''", "'");
    }
    if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
      // JSON string escapes are a subset of YAML double-quoted escapes.
      try {
        return jsonDecode(raw) as String;
      } on FormatException {
        return raw.substring(1, raw.length - 1);
      }
    }
    return raw;
  }

  LineImpl _attach(Document document, LineImpl lineBefore) {
    final indent = lineBefore.childIndent;
    for (final entry in <String, String?>{
      'url': url,
      'ref': ref,
      'path': path,
      // YAML indicators and braces in an unprefixed pattern require quotes.
      'tag_pattern':
          tagPattern == null ? null : "'${tagPattern!.replaceAll("'", "''")}'",
    }.entries) {
      if (entry.value != null) {
        final line = LineImpl.forInsertion(
            document, '$indent${entry.key}: ${entry.value}');
        lineBefore = document.insertAfter(line, lineBefore);
      }
    }
    return lineBefore;
  }
}
