import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory directory;
  late LazyBox<String> box;
  late TranslationCacheRepository repository;

  TranslationCacheRepository createRepository() =>
      TranslationCacheRepository(cacheBox: Future<LazyBox<String>>.value(box));

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'hacki_translation_cache_',
    );
    Hive.init(directory.path);
    box = await Hive.openLazyBox<String>('translations');
    repository = createRepository();
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test(
    'keeps IDs and languages separate and normalizes language tags',
    () async {
      await repository.save(
        commentId: 1,
        targetLanguage: 'es_ES',
        entry: const TranslationCacheEntry(
          sourceText: 'Hello',
          translatedText: 'Hola',
        ),
      );
      final TranslationCacheEntry? entry = await repository.load(
        commentId: 1,
        targetLanguage: 'es-ES',
      );
      expect(entry!.sourceText, 'Hello');
      expect(entry.translatedText, 'Hola');
      expect(
        await repository.load(commentId: 2, targetLanguage: 'es-ES'),
        isNull,
      );
      expect(await repository.load(commentId: 1, targetLanguage: 'fr'), isNull);
    },
  );

  test('retains source and translation after storage is reopened', () async {
    await repository.save(
      commentId: 42,
      targetLanguage: 'fr',
      entry: const TranslationCacheEntry(
        sourceText: 'Hello',
        translatedText: 'Bonjour',
      ),
    );
    await Hive.close();
    box = await Hive.openLazyBox<String>('translations');
    repository = createRepository();
    final TranslationCacheEntry? entry = await repository.load(
      commentId: 42,
      targetLanguage: 'fr',
    );
    expect(entry!.sourceText, 'Hello');
    expect(entry.translatedText, 'Bonjour');
  });

  test('malformed entries are treated as cache misses', () async {
    for (final String value in <String>[
      'not JSON',
      '[]',
      '{"source": 1, "translation": "Hola"}',
      '{"source": "Hello", "translation": ""}',
    ]) {
      await box.put('1_es', value);
      expect(await repository.load(commentId: 1, targetLanguage: 'es'), isNull);
    }
  });

  test('rechecks write validity after lazy storage initialization', () async {
    final Completer<LazyBox<String>> opening = Completer<LazyBox<String>>();
    repository = TranslationCacheRepository(cacheBox: opening.future);
    bool current = true;
    final Future<void> write = repository.save(
      commentId: 1,
      targetLanguage: 'es',
      entry: const TranslationCacheEntry(
        sourceText: 'Old source',
        translatedText: 'Old translation',
      ),
      shouldWrite: () => current,
    );
    current = false;
    opening.complete(box);
    await write;
    expect(box.isEmpty, isTrue);
  });

  test(
    'opens default storage lazily and clears persisted translations',
    () async {
      repository = TranslationCacheRepository();
      expect(Hive.isBoxOpen('commentTranslations'), isFalse);
      await repository.save(
        commentId: 1,
        targetLanguage: 'es',
        entry: const TranslationCacheEntry(
          sourceText: 'Hello',
          translatedText: 'Hola',
        ),
      );
      expect(Hive.isBoxOpen('commentTranslations'), isTrue);
      await repository.clear();
      expect(await repository.load(commentId: 1, targetLanguage: 'es'), isNull);
    },
  );
}
