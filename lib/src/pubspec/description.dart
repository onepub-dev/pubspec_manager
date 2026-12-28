part of 'internal_parts.dart';

/// Describes the pubspec 'description' key
/// and allows you to manage the contents of the description key
///
/// ```dart
/// pubspec.description.set('This is my new package');
/// ```
class Description implements Section {
  /// the section that this entry is associated with.
  MultiLine _multiLine;

  static const keyName = 'description';

  Description._fromLine(LineImpl line) : _multiLine = MultiLine.fromLine(line);

  Description._missing(Document document)
      : _multiLine = MultiLine.missing(document, keyName);

  factory Description._fromString(Document document, String description) {
    if (_yamlLineBreak.hasMatch(description)) {
      return Description._missing(document)..set(description);
    }
    return Description._fromLine(document
        .append(LineDetached('$keyName: ${_encodeSingleLine(description)}')));
  }

  factory Description._fromDocument(Document document) {
    final line = document.findTopLevelKey(keyName);
    if (line.missing) {
      return Description._missing(document);
    }
    return Description._fromLine(line);
  }

  @override
  Comments get comments => _multiLine.comments;

  @override
  List<Line> get lines => _multiLine.lines;

  @override
  bool get missing => _multiLine.missing;

  /// Replace the existing string.
  /// [value] may contain newlines in which case
  /// we will write out a multi-line yaml scalar string.
  /// ```yaml
  /// description: |
  ///   first line
  ///   second line
  /// ```
  void set(String value) =>
      _multiLine.set(_yamlLineBreak.hasMatch(value) || Strings.isBlank(value)
          ? value
          : _encodeSingleLine(value));

  /// Returns the content of the description which could include newlines.
  String get value {
    final raw = _multiLine.value;
    if (!_multiLine.missing &&
        (_multiLine.headerLine.value.startsWith("'") ||
            _multiLine.headerLine.value.startsWith('"'))) {
      try {
        final decoded = loadYaml(_multiLine.headerLine.value);
        if (decoded is String) {
          return decoded;
        }
      } on YamlException {
        // Keep the historic raw value if the description is malformed.
      }
    }
    return raw;
  }

  /// Exact YAML-decoded content, including folded and literal block semantics.
  /// The legacy [value] accessor still omits the trailing newline of blocks.
  String get yamlValue {
    if (_multiLine.missing) {
      return '';
    }
    // Include standalone comment/blank lines which are literal text inside
    // a YAML block scalar rather than comments on the package.
    final rendered =
        _multiLine.document._lines.map((line) => line.render()).join('\n');
    final decoded = loadYaml('$rendered\n') as YamlMap;
    return (decoded[keyName] as String?) ?? '';
  }

  static String _encodeSingleLine(String value) {
    try {
      // A plain scalar is fine only if its YAML interpretation is precisely
      // the caller's text. Otherwise preserve it with single-quote escaping.
      if (loadYaml(value) == value) {
        return value;
      }
    } on YamlException {
      // E.g. a colon followed by whitespace is not a plain scalar.
    }
    return "'${value.replaceAll("'", "''")}'";
  }
}
