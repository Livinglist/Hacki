import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/translation/translation_cubit.dart';
import 'package:hacki/services/native_translation_service.dart';

class _FakeTranslationService implements TranslationService {
  bool available = true;
  final List<(String, String, Completer<String>)> requests =
      <(String, String, Completer<String>)>[];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String> translate({
    required String text,
    required String targetLanguage,
  }) {
    final Completer<String> response = Completer<String>();
    requests.add((text, targetLanguage, response));
    return response.future;
  }
}

void main() {
  late _FakeTranslationService service;
  late TranslationCubit cubit;

  setUp(() {
    service = _FakeTranslationService();
    cubit = TranslationCubit(service: service);
  });

  tearDown(() async {
    await cubit.close();
  });

  test(
    'Off does not request translation; selecting a language enables it',
    () async {
      await cubit.initialize();
      await cubit.translate('Hello');
      expect(service.requests, isEmpty);
      cubit.setTargetLanguage('es');
      expect(cubit.state.enabled, isTrue);
      final Future<void> request = cubit.translate('Hello');
      expect(service.requests.single.$2, 'es');
      service.requests.single.$3.complete('Hola');
      await request;
      expect(cubit.state.translationFor('Hello'), 'Hola');
      cubit.setTargetLanguage('');
      expect(cubit.state.configured, isFalse);
      expect(cubit.state.translationFor('Hello'), isNull);
    },
  );

  test(
    'undo immediately restores originals and ignores late completion',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> request = cubit.translate('Hello');
      expect(cubit.state.pendingCount, 1);
      cubit.toggle();
      expect(cubit.state.enabled, isFalse);
      expect(cubit.state.pendingCount, 0);
      service.requests.single.$3.complete('Hola');
      await request;
      expect(cubit.state.translationFor('Hello'), isNull);
      expect(cubit.state.translations, isEmpty);
    },
  );

  test('availability completion keeps the latest preference', () async {
    final Future<void> initialization = cubit.initialize(targetLanguage: 'es');
    cubit.setTargetLanguage('fr');
    await initialization;
    expect(cubit.state.targetLanguage, 'fr');
    expect(cubit.state.enabled, isTrue);
  });

  test(
    'changing language ignores stale content and requests new target',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> oldRequest = cubit.translate('Hello');
      cubit.setTargetLanguage('fr');
      final Future<void> newRequest = cubit.translate('Hello');
      service.requests[0].$3.complete('Hola');
      service.requests[1].$3.complete('Bonjour');
      await Future.wait(<Future<void>>[oldRequest, newRequest]);
      expect(cubit.state.targetLanguage, 'fr');
      expect(cubit.state.translationFor('Hello'), 'Bonjour');
    },
  );

  test(
    'partial failure preserves successes and retry clears failed entries',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> first = cubit.translate('Hello');
      final Future<void> second = cubit.translate('Goodbye');
      service.requests[0].$3.complete('Hola');
      service.requests[1].$3.completeError(StateError('Offline'));
      await Future.wait(<Future<void>>[first, second]);
      expect(cubit.state.translationFor('Hello'), 'Hola');
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.failures, contains('Goodbye'));
      await cubit.translate('Goodbye');
      expect(service.requests, hasLength(2));
      cubit.retry();
      expect(cubit.state.error, isNull);
      final Future<void> retry = cubit.translate('Goodbye');
      service.requests.last.$3.complete('Adiós');
      await retry;
      expect(cubit.state.translationFor('Goodbye'), 'Adiós');
    },
  );

  test('unavailable platform never requests translation', () async {
    service.available = false;
    await cubit.initialize(targetLanguage: 'es');
    await cubit.translate('Hello');
    expect(cubit.state.available, isFalse);
    expect(service.requests, isEmpty);
  });

  test('completion after disposal does not emit', () async {
    await cubit.initialize(targetLanguage: 'es');
    final Future<void> request = cubit.translate('Hello');
    await cubit.close();
    service.requests.single.$3.complete('Hola');
    await request;
    expect(cubit.state.translations, isEmpty);
  });
}
