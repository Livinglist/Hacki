import 'dart:convert';

import 'package:hacki/l10n/message_formatter.dart';

typedef TranslateBatch =
    Future<Map<String, String>> Function(String language, List<String> sources);

/// A plan is calculated completely before any catalog or index is written.
class CatalogPlan {
  const CatalogPlan({required this.catalogs, required this.missing});

  final Map<String, Map<String, String>> catalogs;
  final Map<String, List<String>> missing;

  bool get needsTranslation =>
      missing.values.any((List<String> v) => v.isNotEmpty);
}

Future<CatalogPlan> planCatalogSync({
  required Set<String> sources,
  required Map<String, Map<String, String>> catalogs,
  TranslateBatch? translate,
}) async {
  final List<String> ordered = sources.toList()..sort();
  final List<String> languages = catalogs.keys.toSet().union(<String>{
    'en',
  }).toList()..sort();
  final Map<String, Map<String, String>> result =
      <String, Map<String, String>>{};
  final Map<String, List<String>> missing = <String, List<String>>{};
  for (final String source in ordered) {
    if (source.isEmpty) throw const FormatException('Empty i18n source string');
    MessageFormatter.validate(source);
  }
  for (final String language in languages) {
    final Map<String, String> previous =
        catalogs[language] ?? <String, String>{};
    final Map<String, String> values = <String, String>{};
    final List<String> absent = <String>[];
    for (final String source in ordered) {
      if (language == 'en') {
        values[source] = source;
      } else if (previous.containsKey(source)) {
        values[source] = previous[source]!;
      } else {
        absent.add(source);
      }
    }
    if (absent.isNotEmpty) missing[language] = absent;
    if (translate != null) {
      for (int start = 0; start < absent.length; start += 20) {
        final List<String> batch = absent.skip(start).take(20).toList();
        final Map<String, String> translated = await translate(language, batch);
        if (!_sameSet(translated.keys.toSet(), batch.toSet())) {
          throw FormatException(
            'Translation API returned wrong keys for $language',
          );
        }
        values.addAll(translated);
      }
    }
    for (final MapEntry<String, String> entry in values.entries) {
      validateTranslation(entry.key, entry.value, language: language);
    }
    result[language] = <String, String>{
      for (final String source in ordered)
        if (values.containsKey(source)) source: values[source]!,
    };
  }
  return CatalogPlan(catalogs: result, missing: missing);
}

void validateTranslation(
  String source,
  String translated, {
  required String language,
}) {
  if (translated.trim().isEmpty) {
    throw FormatException(
      'Empty $language translation for ${jsonEncode(source)}',
    );
  }
  if (!_sameSet(
        MessageFormatter.validate(source),
        MessageFormatter.validate(translated),
      ) ||
      !_sameSet(
        MessageFormatter.pluralArguments(source),
        MessageFormatter.pluralArguments(translated),
      )) {
    throw FormatException(
      'Changed message arguments in $language: ${jsonEncode(source)}',
    );
  }
}

bool _sameSet(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

String encodeCatalog(Map<String, String> values) =>
    '${const JsonEncoder.withIndent('  ').convert(values)}\n';
