part of 'internal_parts.dart';

/// A dependency hosted on an alternate dart repository (such as onepub.dev).
///
/// The yaml form of the dependency is:
///
/// ``` yaml
///   dcli:
///     hosted: https://onepub.dev
///     version: ^2.3.1
/// ```
///
/// If no version is specified then 'any' is assumed.
///
/// See: for dependencies hosted on pub.dev use [DependencyPubHosted]
class DependencyAltHosted extends Dependency implements DependencyVersioned {
  @override
  final SectionImpl _section;

  /// The dependency section this dependency belongs to
  final Dependencies _dependencies;

  String _name;

  String _hostedUrl;

  String? _versionConstraint;

  final LineImpl _line;

  final LineImpl _hostedLine;
  LineImpl _hostedUrlLine;
  final String? hostedName;

  LineImpl _versionLine;

  static const keyName = 'hosted';

  DependencyAltHosted._(
      this._dependencies,
      this._line,
      this._hostedLine,
      this._hostedUrlLine,
      this.hostedName,
      this._versionLine,
      this._section,
      this._name,
      this._hostedUrl,
      this._versionConstraint)
      : super._();

  /// build an [DependencyAltHosted] from an existing line in the document
  factory DependencyAltHosted._fromLine(
      Dependencies dependencies, LineImpl line) {
    final section = SectionImpl.fromLine(line);
    final name = line.key;
    final hostedLine = line.findRequiredKeyChild('hosted');
    final nestedUrl = hostedLine.findKeyChild('url');
    final nestedName = hostedLine.findKeyChild('name');
    final isMapping = !nestedUrl.missing || !nestedName.missing;
    final hostedUrlLine = isMapping ? nestedUrl : hostedLine;
    final hostedUrl = hostedUrlLine.missing ? '' : hostedUrlLine.value.trim();
    final hostedName = nestedName.missing ? null : nestedName.value;
    final versionLine = line.findKeyChild('version');
    final versionConstraint = versionLine.missing ? null : versionLine.value;
    return DependencyAltHosted._(dependencies, line, hostedLine, hostedUrlLine,
        hostedName, versionLine, section, name, hostedUrl, versionConstraint);
  }

  /// Creates an  [DependencyAltHosted] inserting it into the document after
  /// [lineBefore]
  factory DependencyAltHosted._insertAfter(Dependencies dependencies,
      PubSpec pubspec, Line lineBefore, DependencyBuilderAltHosted dependency) {
    final name = dependency.name;
    final hostedUrl = dependency.hostedUrl;
    final versionConstraint = dependency.versionConstraint;

    final line = LineImpl.forInsertion(pubspec.document, '  $name: ');

    lineBefore = pubspec.document.insertAfter(line, lineBefore);
    final hostedLine = LineImpl.forInsertion(
        pubspec.document,
        dependency.hostedName == null
            ? '    $keyName: $hostedUrl'
            : '    $keyName:');
    lineBefore = pubspec.document.insertAfter(hostedLine, lineBefore);
    LineImpl hostedUrlLine;
    if (dependency.hostedName != null) {
      final hostedNameLine = LineImpl.forInsertion(
          pubspec.document, '      name: ${dependency.hostedName}');
      lineBefore = pubspec.document.insertAfter(hostedNameLine, lineBefore);
      hostedUrlLine =
          LineImpl.forInsertion(pubspec.document, '      url: $hostedUrl');
      lineBefore = pubspec.document.insertAfter(hostedUrlLine, lineBefore);
    } else {
      hostedUrlLine = hostedLine;
    }

    LineImpl versionLine;
    if (versionConstraint != null) {
      versionLine = LineImpl.forInsertion(
          pubspec.document, '    version: $versionConstraint');
      lineBefore = pubspec.document.insertAfter(versionLine, lineBefore);
    } else {
      versionLine = LineImpl.missing(pubspec.document, LineType.key);
    }

    return DependencyAltHosted._(
        dependencies,
        line,
        hostedLine,
        hostedUrlLine,
        dependency.hostedName,
        versionLine,
        SectionImpl.fromLine(line),
        name,
        hostedUrl,
        versionConstraint);
  }

  @override
  String get name => _name;

  set name(String name) {
    _validateSingleLine(name);
    _name = name;
    _line.key = name;
  }

  /// The url where this package is hosted.
  /// e.g. https://onepub.dev/packages/money
  String get hostedUrl => _hostedUrl;

  set hostedUrl(String hostedUrl) {
    _validateSingleLine(hostedUrl);
    if (_hostedUrlLine.missing) {
      // A legacy hosted map may omit the URL, indicating the default host.
      _hostedUrlLine = LineImpl.forInsertion(
          _section.document, '${_hostedLine.childIndent}url: $hostedUrl');
      _section.document.insertAfter(_hostedUrlLine, _hostedLine);
      _section._children
          .insert(_section._children.indexOf(_hostedLine) + 1, _hostedUrlLine);
    } else {
      _hostedUrlLine.value = hostedUrl;
    }
    _hostedUrl = hostedUrl;
  }

  /// The version constraint of the dependency.
  /// If no version is provided then `any` is used.
  ///
  ///  e.g. ^1.0.0
  @override
  String get versionConstraint => _versionConstraint ?? 'any';

  @override
  set versionConstraint(String version) {
    _validateSingleLine(version);
    if (_versionLine.missing) {
      _versionLine = LineImpl.forInsertion(
          _section.document, '${_line.childIndent}version: $version');
      _section.appendLine(_versionLine);
    } else {
      _versionLine.value = version;
    }
    _versionConstraint = version;
  }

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
