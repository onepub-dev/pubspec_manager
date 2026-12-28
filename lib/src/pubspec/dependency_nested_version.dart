part of 'internal_parts.dart';

/// Shared outer version constraint on a mapping-form dependency.
class _NestedDependencyVersion {
  final SectionImpl section;
  LineImpl line;

  _NestedDependencyVersion(this.section)
      : line = section.headerLine.findKeyChild('version');

  String get value => line.missing ? 'any' : line.value;

  set value(String value) {
    _validateSingleLine(value);
    if (line.missing) {
      line = LineImpl.forInsertion(
          section.document, '${section.headerLine.childIndent}version: $value');
      section.appendLine(line);
    } else {
      line.value = value;
    }
  }
}
