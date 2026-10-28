part of 'internal_parts.dart';

class Repository extends SectionSingleLine {
  String _url;

  static const keyName = 'repository';

  /// build Repository from an imported document line
  factory Repository._fromDocument(Document document) {
    final line = document.findTopLevelKey(Repository.keyName);
    if (line.missing) {
      return Repository.missing(document);
    } else {
      return Repository._(line);
    }
  }

  Repository._(super.headerLine)
      : _url = headerLine.value,
        super.fromLine();

  Repository.missing(Document document)
      : _url = '',
        super.missing(document, 0, keyName);

  Repository set(String url) {
    _validateSingleLine(url);
    _url = url;
    super.value = url;
    return this;
  }

  String get url => _url;
}
