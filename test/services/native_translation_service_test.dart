import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/services/services.dart';
import 'package:hive/hive.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/logger.dart';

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

List<String> _batchTexts(MethodCall call) {
  expect(call.method, 'translateBatch');
  final Map<Object?, Object?> arguments =
      call.arguments as Map<Object?, Object?>;
  return (arguments['texts']! as List<Object?>).cast<String>();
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

  group('translation diagnostics', () {
    late NativeTranslationService service;
    late MockLogger logger;

    setUp(() {
      logger = MockLogger();
      locator.registerSingleton<Logger>(logger);
      service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
    });
    tearDown(locator.reset);

    Future<void> failTranslation(int id) => expectLater(
      service.translate(
        commentId: id,
        text: 'Private comment $id',
        targetLanguage: 'fr',
      ),
      throwsA(isA<PlatformException>()),
    );

    test('logs safe ML Kit diagnostics once until retry', () async {
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'resetFailures') return null;
        throw PlatformException(
          code: 'model_download_failed',
          message: 'Sensitive URL https://example.com',
          details: <String, Object>{
            'stage': 'model_download',
            'exception': 'MlKitException>IOException',
            'mlKitCode': 13,
            'downloadCode': 1008,
            'reason': 'unexpected user data',
            'text': 'Private comment',
          },
        );
      });

      await failTranslation(1);
      await failTranslation(2);
      final String entry =
          verify(() => logger.e(captureAny<String>())).captured.single
              as String;
      expect(entry, startsWith('[Translation] platform='));
      expect(
        entry,
        contains(
          'source=en target=fr stage=model_download code=model_download_failed',
        ),
      );
      expect(
        entry,
        contains(
          'exception=MlKitException>IOException mlKitCode=13 downloadCode=1008',
        ),
      );
      expect(entry, isNot(contains('Private')));
      expect(entry, isNot(contains('example.com')));
      expect(entry, isNot(contains('user data')));

      service.resetFailures();
      await failTranslation(1);
      verify(() => logger.e(entry)).called(1);
    });

    test(
      'distinguishes plugin and invalid response errors, ignoring cancellation',
      () async {
        expect(await service.isAvailable(), isFalse);
        messenger.setMockMethodCallHandler(channel, (_) async {
          throw PlatformException(code: 'translation_cancelled');
        });
        await failTranslation(1);
        messenger.setMockMethodCallHandler(channel, (_) async => <String>[]);
        await failTranslation(2);
        final List<dynamic> entries = verify(
          () => logger.e(captureAny<String>()),
        ).captured;
        expect(entries, hasLength(2));
        expect(
          entries.first,
          contains('stage=availability code=MissingPluginException'),
        );
        expect(
          entries.last,
          contains('stage=response code=translation_failed'),
        );
      },
    );
  });

  test(
    'new batches wait for failure reset without invalidating cached results',
    () async {
      int translations = 0;
      int resets = 0;
      final Completer<void> reset = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'resetFailures') {
          resets++;
          await reset.future;
          return null;
        }
        translations++;
        return _batchTexts(call);
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      await service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'fr',
      );
      service.resetFailures();
      expect(
        await service.translate(
          commentId: 1,
          text: 'Hello',
          targetLanguage: 'fr',
        ),
        'Hello',
      );
      final Future<String> pending = service.translate(
        commentId: 2,
        text: 'Goodbye',
        targetLanguage: 'fr',
      );
      await pumpEventQueue();
      expect(resets, 1);
      expect(translations, 1);
      expect(
        (await repository.load(
          commentId: 1,
          targetLanguage: 'fr',
        ))!.translatedText,
        'Hello',
      );
      reset.complete();
      expect(await pending, 'Goodbye');
      expect(translations, 2);
      expect(resets, 1);
    },
  );

  test(
    'multiple failure resets complete in order before the next batch',
    () async {
      final List<Completer<void>> resets = <Completer<void>>[
        Completer<void>(),
        Completer<void>(),
      ];
      final List<String> calls = <String>[];
      int resetIndex = 0;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call.method);
        if (call.method == 'resetFailures') {
          await resets[resetIndex++].future;
          return null;
        }
        return _batchTexts(call);
      });
      final NativeTranslationService service =
          NativeTranslationService(
              channel: channel,
              cacheRepository: repository,
            )
            ..resetFailures()
            ..resetFailures();
      final Future<String> pending = service.translate(
        commentId: 1,
        text: 'Hello',
        targetLanguage: 'fr',
      );
      await pumpEventQueue();
      expect(calls, <String>['resetFailures']);
      resets[0].complete();
      await pumpEventQueue();
      expect(calls, <String>['resetFailures', 'resetFailures']);
      resets[1].complete();
      expect(await pending, 'Hello');
      expect(calls, <String>[
        'resetFailures',
        'resetFailures',
        'translateBatch',
      ]);
    },
  );

  for (final Exception failure in <Exception>[
    MissingPluginException(),
    PlatformException(code: 'reset_unavailable'),
  ]) {
    test(
      'an unsupported failure reset does not prevent translation: $failure',
      () async {
        messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
          if (call.method == 'resetFailures') throw failure;
          return _batchTexts(call);
        });
        final NativeTranslationService service = NativeTranslationService(
          channel: channel,
          cacheRepository: repository,
        )..resetFailures();
        expect(
          await service.translate(
            commentId: 1,
            text: 'Hello',
            targetLanguage: 'fr',
          ),
          'Hello',
        );
      },
    );
  }

  test('English target preserves the source without native work', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return <String>['Unexpected native translation'];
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
      final List<String> sources = _batchTexts(call);
      inputs.addAll(sources);
      return sources.map((String source) => source.toUpperCase()).toList();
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

  test(
    'reassembles ordered batch results with protected spans unchanged',
    () async {
      int calls = 0;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls++;
        final List<String> texts = _batchTexts(call);
        expect(texts, <String>['First', 'Second', 'Third']);
        expect(
          (call.arguments as Map<Object?, Object?>)['targetLanguage'],
          'fr',
        );
        return texts.map((String text) => 'T($text)').toList();
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      expect(
        await service.translate(
          commentId: 1,
          text: '  First https://example.com/a?b=1 *Second*.\n\nThird\t ',
          targetLanguage: 'fr',
        ),
        '  T(First) https://example.com/a?b=1 *T(Second)*.\n\nT(Third)\t ',
      );
      expect(calls, 1);
    },
  );

  test(
    'keeps punctuation-only runs local and recognizes Unicode text',
    () async {
      final List<String> inputs = <String>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        final List<String> texts = _batchTexts(call);
        inputs.addAll(texts);
        return texts;
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      const String punctuation = ' ...!? 🧪\n\n*—* `code`';
      expect(
        await service.translate(
          commentId: 1,
          text: punctuation,
          targetLanguage: 'fr',
        ),
        punctuation,
      );
      expect(inputs, isEmpty);
      const String source = '中文\n\nΕλληνικά\n\n𐐀\n\n١٢٣\n\n123';
      expect(
        await service.translate(
          commentId: 2,
          text: source,
          targetLanguage: 'fr',
        ),
        source,
      );
      expect(inputs, <String>['中文', 'Ελληνικά', '𐐀', '١٢٣', '123']);
    },
  );

  test('limits batch count and total UTF-16 text length', () async {
    final List<List<String>> batches = <List<String>>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      final List<String> texts = _batchTexts(call);
      batches.add(texts);
      return texts;
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
    );
    final String short = List<String>.generate(
      70,
      (int index) => 'Part $index',
    ).join('\n\n');
    expect(
      await service.translate(commentId: 1, text: short, targetLanguage: 'fr'),
      short,
    );
    expect(batches.map((List<String> batch) => batch.length), <int>[32, 32, 6]);
    batches.clear();
    final String paragraph = List<String>.filled(600, 'word').join(' ');
    final String long = List<String>.filled(7, paragraph).join('\n\n');
    expect(
      await service.translate(commentId: 2, text: long, targetLanguage: 'fr'),
      long,
    );
    expect(batches.map((List<String> batch) => batch.length), <int>[5, 2]);
    for (final List<String> batch in batches) {
      expect(batch.length, lessThanOrEqualTo(32));
      expect(
        batch.fold<int>(0, (int length, String text) => length + text.length),
        lessThanOrEqualTo(16000),
      );
    }
  });

  test(
    'splits long prose without breaking surrogate pairs or whitespace',
    () async {
      final List<String> inputs = <String>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        final List<String> texts = _batchTexts(call);
        inputs.addAll(texts);
        return texts;
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      final String source =
          ' \t${List<String>.filled(2999, 'x').join()}🧪'
          '${List<String>.filled(3001, 'y').join()}\t ';
      expect(
        await service.translate(
          commentId: 1,
          text: source,
          targetLanguage: 'fr',
        ),
        source,
      );
      expect(inputs, hasLength(3));
      for (final String text in inputs) {
        expect(text.length, lessThanOrEqualTo(3000));
        expect(text.codeUnitAt(0), isNot(inInclusiveRange(0xDC00, 0xDFFF)));
        expect(
          text.codeUnitAt(text.length - 1),
          isNot(inInclusiveRange(0xD800, 0xDBFF)),
        );
      }
    },
  );

  test(
    'keeps boundary whitespace local and discards native result padding',
    () async {
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        final List<String> texts = _batchTexts(call);
        expect(texts.every((String text) => text == text.trim()), isTrue);
        return texts.map((String text) => ' \t$text \n').toList();
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      final String source = ' \t${List<String>.filled(2999, 'x').join()}  y\t ';
      expect(
        await service.translate(
          commentId: 1,
          text: source,
          targetLanguage: 'fr',
        ),
        source,
      );
    },
  );

  for (final (String, Object?) invalid in <(String, Object?)>[
    ('null', null),
    ('not a list', 'invalid'),
    ('too short', <String>['one']),
    ('too long', <String>['one', 'two', 'three']),
    ('empty text', <String>['one', '']),
    ('whitespace text', <String>['one', '  ']),
    ('non-string item', <Object>['one', 7]),
  ]) {
    test(
      'invalid ${invalid.$1} batch fails without caching and can retry',
      () async {
        messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
          _batchTexts(call);
          return invalid.$2;
        });
        final NativeTranslationService service = NativeTranslationService(
          channel: channel,
          cacheRepository: repository,
        );
        await expectLater(
          service.translate(
            commentId: 1,
            text: 'First\n\nSecond',
            targetLanguage: 'fr',
          ),
          throwsA(isA<PlatformException>()),
        );
        expect(
          await repository.load(commentId: 1, targetLanguage: 'fr'),
          isNull,
        );
        messenger.setMockMethodCallHandler(
          channel,
          (MethodCall call) async => _batchTexts(call),
        );
        expect(
          await service.translate(
            commentId: 1,
            text: 'First\n\nSecond',
            targetLanguage: 'fr',
          ),
          'First\n\nSecond',
        );
      },
    );
  }

  test(
    'a later batch failure never persists a partially translated comment',
    () async {
      int calls = 0;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls++;
        return calls == 1 ? _batchTexts(call) : null;
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      final String source = List<String>.generate(
        40,
        (int index) => 'Part $index',
      ).join('\n\n');
      await expectLater(
        service.translate(commentId: 1, text: source, targetLanguage: 'fr'),
        throwsA(isA<PlatformException>()),
      );
      expect(calls, 2);
      expect(await repository.load(commentId: 1, targetLanguage: 'fr'), isNull);
    },
  );

  test(
    '500 formatted comments use 500 batches and cached revisit uses none',
    () async {
      int calls = 0;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls++;
        return _batchTexts(call);
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      String source(int id) =>
          'Read https://example.com and *this*.\n\n'
          'Contact me@example.com and explain.\n\n'
          '<pre><code>print($id);</code></pre> Final paragraph $id.';
      final List<String> translated = await Future.wait<String>(
        List<Future<String>>.generate(
          500,
          (int index) => service.translate(
            commentId: index + 1,
            text: source(index + 1),
            targetLanguage: 'fr',
          ),
        ),
      );
      expect(
        translated,
        List<String>.generate(500, (int index) => source(index + 1)),
      );
      expect(calls, 500);
      final NativeTranslationService revisited = NativeTranslationService(
        channel: channel,
        cacheRepository: repository,
      );
      await Future.wait<String>(
        List<Future<String>>.generate(
          500,
          (int index) => revisited.translate(
            commentId: index + 1,
            text: source(index + 1),
            targetLanguage: 'fr',
          ),
        ),
      );
      expect(calls, 500);
    },
  );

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
        final List<String> sources = _batchTexts(call);
        inputs.addAll(sources);
        return sources.map((String source) => source.toUpperCase()).toList();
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
        final List<String> sources = _batchTexts(call);
        inputs.addAll(sources);
        return sources.map((String source) => source.toUpperCase()).toList();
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
      return translated.future.then((String text) => <String>[text]);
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
      return <String>['translated'];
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
      return response.future.then((String text) => <String>[text]);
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
        (MethodCall call) async => <String>['Hola'],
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
      return <String>['Hola $calls'];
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
      return <String>['Translation $calls'];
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
      return <String>['Hola'];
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

  test('Chinese scripts keep separate persistent translations', () async {
    final List<String> targets = <String>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      expect(_batchTexts(call).single, 'Book');
      final Map<Object?, Object?> args =
          call.arguments as Map<Object?, Object?>;
      final String target = args['targetLanguage']! as String;
      targets.add(target);
      return <String>[if (target == 'zh-hant') '書' else '书'];
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      cacheRepository: repository,
      cacheCapacity: 1,
    );
    Future<String> translate(String target) =>
        service.translate(commentId: 1, text: 'Book', targetLanguage: target);

    expect(await translate('zh-Hans'), '书');
    expect(await translate('zh-Hant'), '書');
    expect(await translate('zh-Hans'), '书');
    expect(await translate('zh-Hant'), '書');
    expect(targets, <String>['zh-hans', 'zh-hant']);
  });

  test('normalized language aliases share the comment cache', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return <String>['Hola'];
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
        final String source = _batchTexts(call).single;
        return (responses[source] = Completer<String>()).future.then(
          (String text) => <String>[text],
        );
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
        return response.future.then((String text) => <String>[text]);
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
      return <String>['Hola'];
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
        (MethodCall call) async => <String>['Hola'],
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
