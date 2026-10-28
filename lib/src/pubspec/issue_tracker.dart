part of 'internal_parts.dart';

/// Describes the url of the package's issue tracker.
class IssueTracker implements Section {
  SectionSingleLine _section;

  String _url;

  static const keyName = 'issue_tracker';

  factory IssueTracker._fromDocument(Document document) {
    final line = document.findTopLevelKey(IssueTracker.keyName);
    if (line.missing) {
      return IssueTracker._missing(document);
    } else {
      return IssueTracker._(line);
    }
  }

  IssueTracker._(LineImpl line)
      : _url = line.value,
        _section = SectionSingleLine.fromLine(line);

  IssueTracker._missing(Document document)
      : _url = '',
        _section = SectionSingleLine.missing(document, 0, keyName);

  /// Set the url of the package's issue tracker.
  IssueTracker set(String url) {
    _validateSingleLine(url);
    _url = url;
    _section.value = url;
    return this;
  }

  /// The url to the package's issue tracker.
  String get value => _url;

  @override
  Comments get comments => _section.comments;

  @override
  List<Line> get lines => _section.lines;

  @override
  bool get missing => _section.missing;
}
