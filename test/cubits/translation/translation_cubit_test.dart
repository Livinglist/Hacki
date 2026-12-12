import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/services/services.dart';

typedef _Request = ({
  int commentId,
  String text,
  String target,
  Completer<String> response,
});

class _FakeTranslationService implements TranslationService {
  bool available = true;
  Future<bool>? availability;
  final List<_Request> requests = <_Request>[];

  @override
  Future<bool> isAvailable() => availability ?? Future<bool>.value(available);

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) {
    final Completer<String> response = Completer<String>();
    requests.add((
      commentId: commentId,
      text: text,
      target: targetLanguage,
      response: response,
    ));
    return response.future;
  }
}

class _RetryableTranslationService extends _FakeTranslationService
    implements RetryableTranslationService {
  int resets = 0;

  @override
  void resetFailures() => resets++;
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

  test('resets preparation only at explicit recovery boundaries', () async {
    final _RetryableTranslationService retryable =
        _RetryableTranslationService();
    await cubit.close();
    service = retryable;
    cubit = TranslationCubit(service: retryable);
    await cubit.initialize(targetLanguage: 'es', initiallyEnabled: false);
    expect(retryable.resets, 1);
    expect(cubit.state.enabled, isFalse);
    cubit.toggle();
    expect(retryable.resets, 2);
    final Future<void> request = cubit.translate(commentId: 1, source: 'Hello');
    retryable.requests.single.response.complete('Hola');
    await request;
    expect(retryable.resets, 2);
    cubit.toggle();
    expect(retryable.resets, 2);
    expect(cubit.state.enabled, isFalse);
    cubit.retry();
    expect(retryable.resets, 3);
    expect(cubit.state.enabled, isFalse);
    cubit
      ..suspend()
      ..resume()
      ..resume();
    expect(retryable.resets, 4);
    expect(cubit.state.enabled, isFalse);
    cubit.setTargetLanguage('fr');
    expect(retryable.resets, 5);
    expect(cubit.state.enabled, isFalse);
    cubit.setTargetLanguage('fr');
    expect(retryable.resets, 5);
    cubit.toggle(targetLanguage: 'de');
    expect(retryable.resets, 6);
    expect(cubit.state.enabled, isTrue);
    cubit.toggle(targetLanguage: 'de');
    expect(retryable.resets, 6);
    expect(cubit.state.enabled, isFalse);
    cubit.toggle();
    expect(retryable.resets, 7);
    cubit.setTargetLanguage('');
    expect(retryable.resets, 8);
    expect(cubit.state.configured, isFalse);
    expect(cubit.state.translations[(1, 'es')]?.translation, 'Hola');
  });

  test(
    'ordinary failed comments do not reset native preparation repeatedly',
    () async {
      final _RetryableTranslationService retryable =
          _RetryableTranslationService();
      await cubit.close();
      service = retryable;
      cubit = TranslationCubit(service: retryable);
      await cubit.initialize(targetLanguage: 'es');
      for (int id = 1; id <= 3; id++) {
        final Future<void> request = cubit.translate(
          commentId: id,
          source: 'Hello',
        );
        retryable.requests.last.response.completeError(
          PlatformException(code: 'TRANSLATION_FAILED'),
        );
        await request;
      }
      expect(retryable.resets, 1);
      expect(cubit.state.failures, hasLength(3));
      cubit.retry();
      expect(retryable.resets, 2);
      expect(cubit.state.failures, isEmpty);
      expect(cubit.state.enabled, isTrue);
    },
  );

  test(
    'Off does not request translation; selecting a language enables it',
    () async {
      await cubit.initialize();
      await cubit.translate(commentId: 1, source: 'Hello');
      expect(service.requests, isEmpty);
      cubit.setTargetLanguage('es');
      expect(cubit.state.enabled, isTrue);
      final Future<void> request = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      expect(service.requests.single.commentId, 1);
      expect(service.requests.single.target, 'es');
      service.requests.single.response.complete('Hola');
      await request;
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
      cubit.setTargetLanguage('');
      expect(cubit.state.configured, isFalse);
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), isNull);
    },
  );

  test('manual entry applies target and hidden display atomically', () async {
    final Completer<bool> availability = Completer<bool>();
    service.availability = availability.future;
    final List<TranslationState> states = <TranslationState>[];
    final StreamSubscription<TranslationState> subscription = cubit.stream
        .listen(states.add);
    final Future<void> initializing = cubit.initialize(
      targetLanguage: 'es',
      initiallyEnabled: false,
    );
    expect(cubit.state.configured, isTrue);
    expect(cubit.state.enabled, isFalse);
    availability.complete(true);
    await initializing;
    await cubit.translate(commentId: 1, source: 'Hello');
    expect(cubit.state.available, isTrue);
    expect(cubit.state.enabled, isFalse);
    expect(states.every((TranslationState state) => !state.enabled), isTrue);
    expect(service.requests, isEmpty);
    cubit.toggle();
    final Future<void> request = cubit.translate(commentId: 1, source: 'Hello');
    service.requests.single.response.complete('Hola');
    await request;
    expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
    await subscription.cancel();
  });

  test(
    'target changes preserve display and Off restores the entry default',
    () async {
      await cubit.initialize(targetLanguage: 'es', initiallyEnabled: false);
      cubit.setTargetLanguage('fr');
      expect(cubit.state.enabled, isFalse);
      cubit
        ..toggle()
        ..setTargetLanguage('de');
      expect(cubit.state.enabled, isTrue);
      cubit
        ..toggle()
        ..setTargetLanguage('fr');
      expect(cubit.state.enabled, isFalse);
      cubit
        ..setTargetLanguage('')
        ..setTargetLanguage('es');
      expect(cubit.state.configured, isTrue);
      expect(cubit.state.enabled, isFalse);
      expect(service.requests, isEmpty);
    },
  );

  test(
    'automatic entry remains the default for newly configured targets',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      expect(cubit.state.enabled, isTrue);
      cubit
        ..toggle()
        ..setTargetLanguage('fr');
      expect(cubit.state.enabled, isFalse);
      cubit
        ..setTargetLanguage('')
        ..setTargetLanguage('es');
      expect(cubit.state.enabled, isTrue);
    },
  );

  test('an explicit action with a new target shows that translation', () async {
    await cubit.initialize(targetLanguage: 'es', initiallyEnabled: false);
    cubit.toggle(targetLanguage: 'fr');
    expect(cubit.state.targetLanguage, 'fr');
    expect(cubit.state.enabled, isTrue);
    cubit.toggle(targetLanguage: 'fr');
    expect(cubit.state.enabled, isFalse);
  });

  test('availability, retry and resume cannot unhide a manual entry', () async {
    final Completer<bool> availability = Completer<bool>();
    service.availability = availability.future;
    final Future<void> initializing = cubit.initialize(
      targetLanguage: 'es',
      initiallyEnabled: false,
    );
    cubit
      ..setTargetLanguage('fr')
      ..suspend()
      ..resume()
      ..retry();
    availability.complete(true);
    await initializing;
    expect(cubit.state.targetLanguage, 'fr');
    expect(cubit.state.enabled, isFalse);
    await cubit.translate(commentId: 1, source: 'Hello');
    expect(service.requests, isEmpty);
  });

  test(
    'a fresh thread reapplies manual entry after the previous thread showed it',
    () async {
      await cubit.initialize(targetLanguage: 'es', initiallyEnabled: false);
      cubit.toggle();
      expect(cubit.state.enabled, isTrue);
      await cubit.close();
      cubit = TranslationCubit(service: service);
      await cubit.initialize(targetLanguage: 'es', initiallyEnabled: false);
      expect(cubit.state.available, isTrue);
      expect(cubit.state.configured, isTrue);
      expect(cubit.state.enabled, isFalse);
    },
  );

  test(
    'duplicate work for the same ID, language and source is skipped',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> request = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      await cubit.translate(commentId: 1, source: 'Hello');
      expect(service.requests, hasLength(1));
      service.requests.single.response.complete('Hola');
      await request;
      await cubit.translate(commentId: 1, source: 'Hello');
      expect(service.requests, hasLength(1));
    },
  );

  test('comments with identical content retain independent IDs', () async {
    await cubit.initialize(targetLanguage: 'es');
    final Future<void> first = cubit.translate(commentId: 1, source: 'Hello');
    final Future<void> second = cubit.translate(commentId: 2, source: 'Hello');
    expect(service.requests.map((_Request request) => request.commentId), <int>[
      1,
      2,
    ]);
    service.requests[0].response.complete('Hola uno');
    service.requests[1].response.complete('Hola dos');
    await Future.wait(<Future<void>>[first, second]);
    expect(
      cubit.state.translationFor(commentId: 1, source: 'Hello'),
      'Hola uno',
    );
    expect(
      cubit.state.translationFor(commentId: 2, source: 'Hello'),
      'Hola dos',
    );
  });

  test(
    'an edited comment requests fresh translation for the same ID',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> first = cubit.translate(commentId: 1, source: 'Hello');
      service.requests.single.response.complete('Hola');
      await first;
      expect(
        cubit.state.translationFor(commentId: 1, source: 'Edited'),
        isNull,
      );
      final Future<void> edited = cubit.translate(
        commentId: 1,
        source: 'Edited',
      );
      expect(service.requests.last.text, 'Edited');
      expect(cubit.state.translations, isEmpty);
      service.requests.last.response.complete('Editado');
      await edited;
      expect(
        cubit.state.translationFor(commentId: 1, source: 'Edited'),
        'Editado',
      );
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), isNull);
    },
  );

  for (final bool oldCompletesFirst in <bool>[true, false]) {
    test('old-source completion cannot replace an edit '
        '(old completes first: $oldCompletesFirst)', () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> old = cubit.translate(commentId: 1, source: 'Hello');
      final Future<void> edited = cubit.translate(
        commentId: 1,
        source: 'Edited',
      );
      expect(service.requests, hasLength(2));
      if (oldCompletesFirst) {
        service.requests[0].response.complete('Hola');
        await old;
        expect(cubit.state.pending[(1, 'es')], 'Edited');
        expect(cubit.state.translations, isEmpty);
      }
      service.requests[1].response.complete('Editado');
      await edited;
      if (!oldCompletesFirst) {
        service.requests[0].response.complete('Hola');
        await old;
      }
      expect(cubit.state.pendingCount, 0);
      expect(
        cubit.state.translationFor(commentId: 1, source: 'Edited'),
        'Editado',
      );
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), isNull);
    });
  }

  test(
    'an old-source failure does not fail an edited pending comment',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> old = cubit.translate(commentId: 1, source: 'Hello');
      final Future<void> edited = cubit.translate(
        commentId: 1,
        source: 'Edited',
      );
      service.requests[0].response.completeError(StateError('Offline'));
      await old;
      expect(cubit.state.pending[(1, 'es')], 'Edited');
      expect(cubit.state.failures, isEmpty);
      expect(cubit.state.error, isNull);
      service.requests[1].response.complete('Editado');
      await edited;
    },
  );

  test(
    'undo immediately restores originals and ignores late completion',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> request = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      expect(cubit.state.pendingCount, 1);
      cubit.toggle();
      expect(cubit.state.enabled, isFalse);
      expect(cubit.state.pendingCount, 0);
      service.requests.single.response.complete('Hola');
      await request;
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), isNull);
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
    'language change ignores stale requests and keeps cached languages',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> cached = cubit.translate(
        commentId: 2,
        source: 'Thanks',
      );
      service.requests.single.response.complete('Gracias');
      await cached;
      final Future<void> old = cubit.translate(commentId: 1, source: 'Hello');
      cubit.setTargetLanguage('fr');
      expect(
        cubit.state.translationFor(commentId: 2, source: 'Thanks'),
        isNull,
      );
      final Future<void> current = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      service.requests[1].response.complete('Hola');
      service.requests[2].response.complete('Bonjour');
      await Future.wait(<Future<void>>[old, current]);
      expect(
        cubit.state.translationFor(commentId: 1, source: 'Hello'),
        'Bonjour',
      );
      cubit.setTargetLanguage('es');
      expect(
        cubit.state.translationFor(commentId: 2, source: 'Thanks'),
        'Gracias',
      );
      await cubit.translate(commentId: 2, source: 'Thanks');
      expect(service.requests, hasLength(3));
    },
  );

  test(
    'partial failure preserves successes and retry permits fresh work',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> first = cubit.translate(commentId: 1, source: 'Hello');
      final Future<void> second = cubit.translate(
        commentId: 2,
        source: 'Goodbye',
      );
      service.requests[0].response.complete('Hola');
      service.requests[1].response.completeError(StateError('Offline'));
      await Future.wait(<Future<void>>[first, second]);
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.hasFailed(commentId: 2, source: 'Goodbye'), isTrue);
      expect(cubit.state.hasFailed(commentId: 2, source: 'Edited'), isFalse);
      await cubit.translate(commentId: 2, source: 'Goodbye');
      expect(service.requests, hasLength(2));
      cubit.retry();
      expect(cubit.state.error, isNull);
      final Future<void> retry = cubit.translate(
        commentId: 2,
        source: 'Goodbye',
      );
      service.requests.last.response.complete('Adiós');
      await retry;
      expect(
        cubit.state.translationFor(commentId: 2, source: 'Goodbye'),
        'Adiós',
      );
    },
  );

  test('edited text does not inherit a failure for its ID', () async {
    await cubit.initialize(targetLanguage: 'es');
    final Future<void> first = cubit.translate(commentId: 1, source: 'Hello');
    service.requests.single.response.completeError(StateError('Offline'));
    await first;
    final Future<void> edited = cubit.translate(commentId: 1, source: 'Edited');
    expect(service.requests, hasLength(2));
    expect(cubit.state.failures, isEmpty);
    service.requests.last.response.complete('Editado');
    await edited;
  });

  test(
    'retains all loaded translations and reuses them on display changes',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      for (int id = 1; id <= 300; id++) {
        final Future<void> request = cubit.translate(
          commentId: id,
          source: 'Hello',
        );
        service.requests.last.response.complete('Hola $id');
        await request;
      }
      expect(cubit.state.translations, hasLength(300));
      for (int id = 1; id <= 300; id++) {
        expect(
          cubit.state.translationFor(commentId: id, source: 'Hello'),
          'Hola $id',
        );
      }
      cubit.toggle();
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), isNull);
      cubit
        ..toggle()
        ..setTargetLanguage('fr')
        ..setTargetLanguage('es');
      for (int id = 1; id <= 300; id++) {
        await cubit.translate(commentId: id, source: 'Hello');
      }
      expect(service.requests, hasLength(300));
      expect(
        cubit.state.translationFor(commentId: 1, source: 'Hello'),
        'Hola 1',
      );
    },
  );

  test('loaded failures stay suppressed until an explicit retry', () async {
    await cubit.initialize(targetLanguage: 'es');
    for (int id = 1; id <= 300; id++) {
      final Future<void> request = cubit.translate(
        commentId: id,
        source: 'Hello',
      );
      service.requests.last.response.completeError(StateError('Unavailable'));
      await request;
    }
    expect(cubit.state.failures, hasLength(300));
    for (int id = 1; id <= 300; id++) {
      await cubit.translate(commentId: id, source: 'Hello');
    }
    expect(service.requests, hasLength(300));
    cubit.retry();
    final Future<void> retry = cubit.translate(commentId: 1, source: 'Hello');
    expect(service.requests, hasLength(301));
    service.requests.last.response.complete('Hola');
    await retry;
    expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
  });

  test('suspension blocks work until an idempotent resume', () async {
    await cubit.initialize(targetLanguage: 'es');
    cubit
      ..suspend()
      ..suspend();
    await cubit.translate(commentId: 1, source: 'Hello');
    expect(service.requests, isEmpty);
    cubit
      ..resume()
      ..resume();
    final Future<void> request = cubit.translate(commentId: 1, source: 'Hello');
    expect(service.requests, hasLength(1));
    service.requests.single.response.complete('Hola');
    await request;
    expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
  });

  test(
    'a late cancellation cannot fail a resumed same-source request',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> old = cubit.translate(commentId: 1, source: 'Hello');
      cubit.suspend();
      expect(cubit.state.pending, isEmpty);
      cubit.resume();
      final Future<void> current = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      service.requests.first.response.completeError(
        PlatformException(code: 'CANCELLED'),
      );
      await old;
      expect(cubit.state.pending[(1, 'es')], 'Hello');
      expect(cubit.state.failures, isEmpty);
      expect(cubit.state.error, isNull);
      service.requests.last.response.complete('Hola');
      await current;
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
    },
  );

  test(
    'suspend and resume retain successes and respect hidden or Off mode',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> request = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      service.requests.single.response.complete('Hola');
      await request;
      cubit
        ..toggle()
        ..suspend()
        ..resume();
      expect(cubit.state.enabled, isFalse);
      expect(cubit.state.targetLanguage, 'es');
      expect(cubit.state.translations[(1, 'es')]?.translation, 'Hola');
      cubit.toggle();
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
      await cubit.translate(commentId: 1, source: 'Hello');
      expect(service.requests, hasLength(1));
      cubit
        ..suspend()
        ..setTargetLanguage('')
        ..resume();
      expect(cubit.state.configured, isFalse);
      expect(cubit.state.enabled, isFalse);
    },
  );

  for (final String code in <String>['CANCELLED', 'translation_cancelled']) {
    test('$code is quiet and waits for resume before retrying', () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> request = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      service.requests.single.response.completeError(
        PlatformException(code: code),
      );
      await request;
      expect(cubit.state.error, isNull);
      expect(cubit.state.hasFailed(commentId: 1, source: 'Hello'), isTrue);
      await cubit.translate(commentId: 1, source: 'Hello');
      expect(service.requests, hasLength(1));
      cubit
        ..suspend()
        ..resume();
      final Future<void> retry = cubit.translate(commentId: 1, source: 'Hello');
      expect(service.requests, hasLength(2));
      service.requests.last.response.complete('Hola');
      await retry;
      expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), 'Hola');
    });
  }

  test(
    'genuine foreground errors remain visible until an actual resume',
    () async {
      await cubit.initialize(targetLanguage: 'es');
      final Future<void> request = cubit.translate(
        commentId: 1,
        source: 'Hello',
      );
      service.requests.single.response.completeError(
        PlatformException(code: 'TRANSLATION_FAILED'),
      );
      await request;
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.hasFailed(commentId: 1, source: 'Hello'), isTrue);
      cubit.resume();
      expect(cubit.state.error, isNotNull);
      final Future<void> interrupted = cubit.translate(
        commentId: 2,
        source: 'Goodbye',
      );
      service.requests.last.response.completeError(
        PlatformException(code: 'CANCELLED'),
      );
      await interrupted;
      expect(cubit.state.error, isNotNull);
      cubit.suspend();
      expect(cubit.state.error, isNull);
      cubit.resume();
      expect(cubit.state.failures, isEmpty);
      expect(cubit.state.enabled, isTrue);
      expect(cubit.state.targetLanguage, 'es');
    },
  );

  test('unavailable platform never requests translation', () async {
    service.available = false;
    await cubit.initialize(targetLanguage: 'es');
    await cubit.translate(commentId: 1, source: 'Hello');
    expect(cubit.state.available, isFalse);
    expect(service.requests, isEmpty);
  });

  test('completion after disposal does not emit', () async {
    await cubit.initialize(targetLanguage: 'es');
    final Future<void> request = cubit.translate(commentId: 1, source: 'Hello');
    await cubit.close();
    service.requests.single.response.complete('Hola');
    await request;
    expect(cubit.state.translations, isEmpty);
  });
}
