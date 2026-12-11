import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/services/native_translation_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('test/hacki/translation');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('English target preserves the source without native work', () async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls++;
      return 'Unexpected native translation';
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
    );
    expect(
      await service.translate(text: 'Hello', targetLanguage: 'en'),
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
    );
    const String source =
        'read https://example.com/A?q=b or me@example.com and *this*\n\n'
        'write mailto:me@example.com?subject=Hello\n'
        '<pre><code>let x = 1;\nprint(x)</code></pre> `code` end';
    expect(
      await service.translate(text: source, targetLanguage: 'es'),
      'READ https://example.com/A?q=b OR me@example.com AND *THIS*\n\n'
      'WRITE mailto:me@example.com?subject=Hello\n'
      '<pre><code>let x = 1;\nprint(x)</code></pre> `code` END',
    );
    expect(inputs, <String>['read', 'or', 'and', 'this', 'write', 'end']);
  });

  test('deduplicates in-flight requests and reuses cached results', () async {
    final Completer<String> translated = Completer<String>();
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) {
      calls++;
      return translated.future;
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
    );
    final Future<String> first = service.translate(
      text: 'Hello',
      targetLanguage: 'es',
    );
    final Future<String> second = service.translate(
      text: 'Hello',
      targetLanguage: 'es',
    );
    await pumpEventQueue();
    expect(calls, 1);
    translated.complete('Hola');
    expect(await first, 'Hola');
    expect(await second, 'Hola');
    expect(
      await service.translate(text: 'Hello', targetLanguage: 'es'),
      'Hola',
    );
    expect(calls, 1);
  });

  test(
    'content and target changes miss cache and oldest entries expire',
    () async {
      int calls = 0;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls++;
        return 'translated';
      });
      final NativeTranslationService service = NativeTranslationService(
        channel: channel,
        cacheCapacity: 1,
      );
      await service.translate(text: 'one', targetLanguage: 'es');
      await service.translate(text: 'two', targetLanguage: 'es');
      await service.translate(text: 'one', targetLanguage: 'es');
      await service.translate(text: 'one', targetLanguage: 'fr');
      expect(calls, 4);
    },
  );

  test('limits concurrent native requests', () async {
    final List<Completer<String>> responses = <Completer<String>>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) {
      final Completer<String> response = Completer<String>();
      responses.add(response);
      return response.future;
    });
    final NativeTranslationService service = NativeTranslationService(
      channel: channel,
      maxConcurrentRequests: 1,
    );
    final Future<String> first = service.translate(
      text: 'one',
      targetLanguage: 'es',
    );
    final Future<String> second = service.translate(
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
      );
      expect(await service.isAvailable(), isFalse);
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        throw PlatformException(code: 'model_download_failed');
      });
      await expectLater(
        service.translate(text: 'Hello', targetLanguage: 'es'),
        throwsA(isA<PlatformException>()),
      );
      messenger.setMockMethodCallHandler(
        channel,
        (MethodCall call) async => 'Hola',
      );
      expect(
        await service.translate(text: 'Hello', targetLanguage: 'es'),
        'Hola',
      );
    },
  );
}
