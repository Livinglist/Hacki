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
      iosNotes = (json['iosNotes'] as String?)?.trim();

  static const String assetPath = 'assets/changelog.json';

  final String tag;
  final DateTime? publishedAt;
  final String notes;
  final String? iosNotes;

  String get version => tag.startsWith('v') ? tag.substring(1) : tag;

  /// Unreleased highlights are translated one paragraph at a time.
  Iterable<String> highlights({required bool includeIos}) sync* {
    if (includeIos && iosNotes != null) yield iosNotes!;
    yield* notes.split('\n\n').where((String text) => text.isNotEmpty);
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
