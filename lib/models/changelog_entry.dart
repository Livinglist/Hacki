import 'dart:convert';

typedef ChangelogLine = ({String prefix, String text, String suffix});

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
  static final RegExp _marker = RegExp('^(?:#{1,6}|[-*•]) ');
  static final RegExp _comparison = RegExp(
    r'^\*\*Full Changelog\*\*: (https://github\.com/Livinglist/Hacki/compare/\S+)$',
  );
  static final RegExp _credit = RegExp(
    r' (?<open>\(?)by (?<author>@[\w-]+) in '
    r'(?<url>https://github\.com/Livinglist/Hacki/pull/(?<number>\d+))(?<close>\)?)$',
  );

  final String tag;
  final DateTime? publishedAt;
  final String notes;
  final String? androidNotes;
  final String? iosNotes;

  String get version => tag.startsWith('v') ? tag.substring(1) : tag;

  /// Separates translatable text from Markdown markers and GitHub links.
  Iterable<ChangelogLine> noteLines({
    bool includeAndroid = false,
    bool includeIos = false,
    String Function(String author, String pullRequest)? formatCredit,
  }) sync* {
    final List<String> sections = notes.split('\n\n');
    final String? footer = _comparison.hasMatch(sections.last)
        ? sections.removeLast()
        : null;
    final String markdown = <String>[
      ...sections,
      if (includeAndroid) ?androidNotes,
      if (includeIos) ?iosNotes,
      ?footer,
    ].join('\n\n');
    for (final String raw in const LineSplitter().convert(markdown)) {
      final String line = raw.trimRight();
      final RegExpMatch? comparison = _comparison.firstMatch(line);
      if (comparison != null) {
        yield (
          prefix: '[',
          text: 'Full Changelog',
          suffix: '](${comparison[1]})',
        );
        continue;
      }
      final String prefix = _marker.stringMatch(line) ?? '';
      final String body = line.substring(prefix.length);
      final RegExpMatch? credit = _credit.firstMatch(body);
      final String text = body.substring(0, credit?.start);
      String suffix = raw.substring(prefix.length + text.length);
      if (credit != null && formatCredit != null) {
        final String link =
            '[#${credit.namedGroup('number')}](${credit.namedGroup('url')})';
        final String label = formatCredit(credit.namedGroup('author')!, link);
        suffix =
            ' ${credit.namedGroup('open')}$label${credit.namedGroup('close')}';
      }
      yield (prefix: prefix, text: text, suffix: suffix);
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
