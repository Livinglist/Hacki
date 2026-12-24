import 'dart:convert';

class ChangelogEntry {
  ChangelogEntry.fromJson(Map<String, dynamic> json)
    : tag = json['tag'] as String,
      publishedAt = switch (json['publishedAt']) {
        null => null,
        final String date => DateTime.parse(date),
        _ => throw const FormatException('Invalid publication date'),
      },
      notes = (json['notes'] as String).trim(),
      androidNotes = (json['androidNotes'] as String?)?.trim(),
      iosNotes = (json['iosNotes'] as String?)?.trim();

  static const String assetPath = 'assets/changelog.json';
  static final RegExp _marker = RegExp('^(?:#{1,6}|[-*]) ');

  final String tag;
  final DateTime? publishedAt;
  final String notes;
  final String? androidNotes;
  final String? iosNotes;

  String get version => tag.startsWith('v') ? tag.substring(1) : tag;

  /// Keeps Markdown headings and bullet markers out of translation keys.
  Iterable<({String prefix, String text})> noteLines({
    bool includeAndroid = false,
    bool includeIos = false,
  }) sync* {
    final String markdown = <String>[
      notes,
      if (includeAndroid) ?androidNotes,
      if (includeIos) ?iosNotes,
    ].join('\n\n');
    for (final String line in const LineSplitter().convert(markdown)) {
      final String prefix = _marker.stringMatch(line) ?? '';
      yield (prefix: prefix, text: line.substring(prefix.length));
    }
  }

  static List<ChangelogEntry> parse(String source) {
    final List<dynamic> entries = jsonDecode(source) as List<dynamic>;
    return entries
        .cast<Map<String, dynamic>>()
        .map(ChangelogEntry.fromJson)
        .toList()
      ..sort((ChangelogEntry a, ChangelogEntry b) {
        final DateTime? first = a.publishedAt;
        final DateTime? second = b.publishedAt;
        if (first == null) return second == null ? 0 : 1;
        if (second == null) return -1;
        return first.compareTo(second);
      });
  }
}
