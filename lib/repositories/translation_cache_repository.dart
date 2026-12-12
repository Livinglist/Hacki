import 'dart:convert';

import 'package:hive/hive.dart';

class TranslationCacheEntry {
  const TranslationCacheEntry({
    required this.sourceText,
    required this.translatedText,
  });

  final String sourceText;
  final String translatedText;
}

/// Persists translations separately from canonical Hacker News comments.
class TranslationCacheRepository {
  TranslationCacheRepository({Future<LazyBox<String>>? cacheBox})
    : _box = cacheBox;

  static const String _boxName = 'commentTranslations';
  Future<LazyBox<String>>? _box;

  static String normalizeLanguage(String language) =>
      language.trim().replaceAll('_', '-').toLowerCase();

  String _key(int commentId, String language) =>
      '${commentId}_${normalizeLanguage(language)}';

  Future<LazyBox<String>> _getBox() =>
      _box ??= Hive.openLazyBox<String>(_boxName);

  Future<TranslationCacheEntry?> load({
    required int commentId,
    required String targetLanguage,
  }) async {
    final LazyBox<String> box = await _getBox();
    final String? saved = await box.get(_key(commentId, targetLanguage));
    if (saved == null) return null;
    try {
      final Object? decoded = jsonDecode(saved);
      if (decoded is! Map<String, dynamic>) return null;
      final Object? source = decoded['source'];
      final Object? translated = decoded['translation'];
      if (source is! String || translated is! String || translated.isEmpty) {
        return null;
      }
      return TranslationCacheEntry(
        sourceText: source,
        translatedText: translated,
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> save({
    required int commentId,
    required String targetLanguage,
    required TranslationCacheEntry entry,
    bool Function()? shouldWrite,
  }) async {
    final LazyBox<String> box = await _getBox();
    // Opening storage can be asynchronous. Recheck after it resolves so that
    // an edited comment or clear-cache action can invalidate pending writes.
    if (shouldWrite != null && !shouldWrite()) return;
    await box.put(
      _key(commentId, targetLanguage),
      jsonEncode(<String, String>{
        'source': entry.sourceText,
        'translation': entry.translatedText,
      }),
    );
  }

  Future<void> clear() async => (await _getBox()).clear();
}
