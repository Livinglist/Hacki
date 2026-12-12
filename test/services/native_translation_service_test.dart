import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/services/services.dart';
import 'package:hive/hive.dart';

class _UnavailableCacheRepository extends TranslationCacheRepository {
  @override
  Future<TranslationCacheEntry?> load({
    required int commentId,
    required String targetLanguage,
  }) async => throw StateError('Storage unavailable');

  @override
  Future<void> save({
    required int commentId,
    required String targetLanguage,
    required TranslationCacheEntry entry,
    bool Function()? shouldWrite,
  }) async => throw StateError('Storage unavailable');
}

class _GatedCacheRepository extends TranslationCacheRepository {
  _GatedCacheRepository({super.cacheBox});

  final Completer<void> saving = Completer<void>();
  final Completer<void> resume = Completer<void>();

  @override
  Future<void> save({
    required int commentId,
    required String targetLanguage,
    required TranslationCacheEntry entry,
    bool Function()? shouldWrite,
  }) async {
    saving.complete();
    await resume.future;
    await super.save(
      commentId: commentId,
      targetLanguage: targetLanguage,
      entry: entry,
      shouldWrite: shouldWrite,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('test/hacki/translation');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory directory;
  late LazyBox<String> cacheBox;
  late TranslationCacheRepository repository;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'hacki_translation_test_',
    );
    Hive.init(directory.path);
    cacheBox = await Hive.openLazyBox<String>('translations');
    repository = TranslationCacheRepository(
      cacheBox: Future<LazyBox<String>>.value(cacheBox),
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('English target preserves the source without native work', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Unexpected native translation';
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'en',
      ),
      'Hello',
    );
    expect(calls, 0);
  });

  test('preserves URLs, code, paragraph breaks and emphasis markers', () async {
    final List<String> inputs = <String>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      final Map<Object?, Object?> arguments =
          call.arguments as Map<Object?, Object?>;
      final String source = arguments['text']! as String;
      inputs.add(source);
      return source.toUpperCase();
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    const String source =
        'read https://example.com/A?q=b or me@example.com and *this*\n\n'
        'write mailto:me@example.com?subject=Hello\n'
        '<pre><code>let x = 1;\nprint(x)</code></pre> `code` end';
    expect(
      await service.translate(commentId: 1, text: source, targetLanguage: 'es'),
      'READ https://example.com/A?q=b OR me@example.com AND *THIS*\n\n'
      'WRITE mailto:me@example.com?subject=Hello\n'
      '<pre><code>let x = 1;\nprint(x)</code></pre> `code` END',
    );
    expect(inputs, <String>['read', 'or', 'and', 'this', 'write', 'end']);
  });

  for (final String address in <String>[
    'billing=orders@example.com',
    "o'hara@example.com",
    r"""!#$%&'*+-/=?^_`{|}~.user@example.com""",
    '`user`@example.com',
    '`code`foo@example.com',
    '`a`.b+c@example.com',
    '"some code"@example.com',
    r'"escaped\"quote"@example.com',
  ]) {
    test('protects the complete email address $address', () async {
      final List<String> inputs = <String>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        final String source =
            (call.arguments as Map<Object?, Object?>)['text']! as String;
        inputs.add(source);
        return source.toUpperCase();
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      expect(
        await service.translate(
          commentId: 1,
          text: 'contact $address for help',
          targetLanguage: 'es',
        ),
        'CONTACT $address FOR HELP',
      );
      expect(inputs, <String>['contact', 'for help']);
    });
  }

  test(
    'preserves email-looking inline code and code followed by @text',
    () async {
      final List<String> inputs = <String>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        final String source =
            (call.arguments as Map<Object?, Object?>)['text']! as String;
        inputs.add(source);
        return source.toUpperCase();
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      expect(
        await service.translate(
          commentId: 1,
          text:
              'read `mail@example.com more code` and '
              '`some code`@example.com end',
          targetLanguage: 'es',
        ),
        'READ `mail@example.com more code` AND `some code`@EXAMPLE.COM END',
      );
      expect(inputs, <String>['read', 'and', '@example.com end']);
    },
  );

  test('deduplicates in-flight requests and reuses cached results', () async {
    final Completer<String> translated = Completer<String>();
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) {
      calls++;
      return translated.future;
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    final Future<String> first = service.translate(
      commentId: 1,
      text: 'Hello',
      targetLanguage: 'es',
    );
    final Future<String> second = service.translate(
      commentId: 1,
      text: 'Hello',
      targetLanguage: 'es',
    );
    await pumpEventQueue();
    expect(calls, 1);
    translated.complete('Hola');
    expect(await first, 'Hola');
    expect(await second, 'Hola');
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola',
    );
    expect(calls, 1);
  });

  test('edited source and target changes miss cached translations', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'translated';
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
      cacheCapacity: 1,
    );
    await service.translate(commentId: 1, text: 'one', targetLanguage: 'es');
    await service.translate(commentId: 1, text: 'two', targetLanguage: 'es');
    await service.translate(commentId: 1, text: 'one', targetLanguage: 'es');
    await service.translate(commentId: 1, text: 'one', targetLanguage: 'fr');
    expect(calls, 4);
  });

  test('limits concurrent native requests', () async {
    final List<Completer<String>> responses = <Completer<String>>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) {
      final Completer<String> response = Completer<String>();
      responses.add(response);
      return response.future;
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
      maxConcurrentRequests: 1,
    );
    final Future<String> first = service.translate(
      commentId: 1,
      text: 'one',
      targetLanguage: 'es',
    );
    final Future<String> second = service.translate(
      commentId: 1,
      text: 'two',
      targetLanguage: 'es',
    );
    await pumpEventQueue();
    expect(responses, hasLength(1));
    responses[0].complete('uno');
    expect(await first, 'uno');
    await pumpEventQueue();
    expect(responses, hasLength(2));
    responses[1].complete('dos');
    expect(await second, 'dos');
  });

  test(
    'failed requests can be retried and missing plugin is unavailable',
    () async {
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      expect(await service.isAvailable(), isFalse);
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        throw PlatformException(code: 'model_download_failed');
      });
      await expectLater(
        service.translate(commentId: 1, text: 'Hello', targetLanguage: 'es'),
        throwsA(isA<PlatformException>()),
      );
      expect(await repository.load(commentId: 1, targetLanguage: 'es'), isNull);
      messenger.setMockMethodCallHandler(
        channel,
        (MethodCall call) async => 'Hola',
      );
      expect(
        await service.translate(
          commentId: 1,
          text: 'Hello',
          targetLanguage: 'es',
        ),
        'Hola',
      );
    },
  );

  test('identical text on separate IDs has separate cache entries', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Hola $calls';
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola 1',
    );
    expect(
      await service.translate(
        commentId: 2,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola 2',
    );
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola 1',
    );
    expect(calls, 2);
  });

  test('disk cache survives hot eviction and language switchback', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Translation $calls';
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
      cacheCapacity: 1,
    );
    await service.translate(commentId: 1, text: 'Hello', targetLanguage: 'es');
    await service.translate(
      commentId: 2,
      text: 'Goodbye',
      targetLanguage: 'es',
    );
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Translation 1',
    );
    await service.translate(commentId: 1, text: 'Hello', targetLanguage: 'fr');
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Translation 1',
    );
    expect(calls, 3);
  });

  test('reopened storage and a new service reuse persisted results', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Hola';
    });
    final NativeTranslationService initial = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    await initial.translate(commentId: 1, text: 'Hello', targetLanguage: 'es');
    await Hive.close();
    cacheBox = await Hive.openLazyBox<String>('translations');
    repository = TranslationCacheRepository(
      cacheBox: Future<LazyBox<String>>.value(cacheBox),
    );
    final NativeTranslationService reopened = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    expect(
      await reopened.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola',
    );
    expect(calls, 1);
  });

  test('normalized language aliases share the comment cache', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Hola';
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    await service.translate(
      commentId: 1,
      text: 'Hello',
      targetLanguage: 'es_ES',
    );
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es-ES',
      ),
      'Hola',
    );
    expect(calls, 1);
  });

  test(
    'late older source does not overwrite an edited comment result',
    () async {
      final Map<String, Completer<String>> responses =
          <String, Completer<String>>{};
      int calls = 0;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) {
        calls++;
        final String source =
            (call.arguments as Map<Object?, Object?>)['text']! as String;
        return (responses[source] = Completer<String>()).future;
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      final Future<String> old = service.translate(
        commentId: 1,
        text: 'Old source',
        targetLanguage: 'es',
      );
      await pumpEventQueue();
      final Future<String> edited = service.translate(
        commentId: 1,
        text: 'Edited source',
        targetLanguage: 'es',
      );
      await pumpEventQueue();
      responses['Edited source']!.complete('Nuevo');
      expect(await edited, 'Nuevo');
      responses['Old source']!.complete('Viejo');
      expect(await old, 'Viejo');
      expect(
        (await repository.load(commentId: 1, targetLanguage: 'es'))!.sourceText,
        'Edited source',
      );
      expect(
        await service.translate(
          commentId: 1,
          text: 'Edited source',
          targetLanguage: 'es',
        ),
        'Nuevo',
      );
      expect(calls, 2);
    },
  );

  test(
    'clear invalidates old writes without removing newer in-flight work',
    () async {
      final List<Completer<String>> responses = <Completer<String>>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) {
        final Completer<String> response = Completer<String>();
        responses.add(response);
        return response.future;
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      final Future<String> old = service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      );
      await pumpEventQueue();
      await service.clearCache();
      final Future<String> fresh = service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      );
      await pumpEventQueue();
      expect(responses, hasLength(2));
      responses[0].complete('Old result');
      expect(await old, 'Old result');
      expect(await repository.load(commentId: 1, targetLanguage: 'es'), isNull);
      final Future<String> shared = service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      );
      await pumpEventQueue();
      expect(responses, hasLength(2));
      responses[1].complete('Fresh result');
      expect(await fresh, 'Fresh result');
      expect(await shared, 'Fresh result');
      await service.clearCache();
      expect(cacheBox.isEmpty, isTrue);
    },
  );

  test('same-source hot hits retain a pending persistent write', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Hola';
    });
    final _GatedCacheRepository gated = _GatedCacheRepository(
      cacheBox: Future<LazyBox<String>>.value(cacheBox),
    );
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: gated,
    );
    final Future<String> first = service.translate(
      commentId: 1,
      text: 'Hello',
      targetLanguage: 'es',
    );
    await gated.saving.future;
    expect(
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola',
    );
    gated.resume.complete();
    expect(await first, 'Hola');
    expect(
      (await repository.load(
        commentId: 1,
        targetLanguage: 'es',
      ))!.translatedText,
      'Hola',
    );

    await Hive.close();
    cacheBox = await Hive.openLazyBox<String>('translations');
    final NativeTranslationService reopened = NativeTranslationService(
      channel: channel,
      cacheRepository: TranslationCacheRepository(
        cacheBox: Future<LazyBox<String>>.value(cacheBox),
      ),
    );
    expect(
      await reopened.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'es',
      ),
      'Hola',
    );
    expect(calls, 1);
  });

  test(
    'storage errors do not discard a successful native translation',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (MethodCall call) async => 'Hola',
      );
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: _UnavailableCacheRepository(),
      );
      expect(
        await service.translate(
          commentId: 1,
          text: 'Hello',
          targetLanguage: 'es',
        ),
        'Hola',
      );
    },
  );
}
