part of 'internal_parts.dart';

// YAML 1.1 also treats NEL, LS and PS as line breaks. Reject actual breaks,
// not escaped sequences in quoted YAML (for example, "hello\\nworld").
final _yamlLineBreak = RegExp(r'[\n\r\u0085\u2028\u2029]');

void _validateSingleLine(String? value) {
  if (value != null && _yamlLineBreak.hasMatch(value)) {
    throw ArgumentError('YAML keys, single-line values and comments must not '
        'contain line breaks.');
  }
}
