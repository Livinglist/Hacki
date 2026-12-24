import 'dart:convert';

class ChangelogEntry {
  ChangelogEntry.fromJson(Map<String, dynamic> json)
    : tag = json['tag'] as String,
      publishedAt = DateTime.parse(json['publishedAt'] as String),
      notes = (json['notes'] as String).trim();

  final String tag;
  final DateTime publishedAt;
  final String notes;

  static List<ChangelogEntry> parse(String source) {
    final List<dynamic> entries = jsonDecode(source) as List<dynamic>;
    return entries
        .cast<Map<String, dynamic>>()
        .map(ChangelogEntry.fromJson)
        .toList()
      ..sort(
        (ChangelogEntry a, ChangelogEntry b) =>
            a.publishedAt.compareTo(b.publishedAt),
      );
  }
}
