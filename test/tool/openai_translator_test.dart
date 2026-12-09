import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../tool/i18n/openai_translator.dart';

const String _key = 'test-secret-must-not-appear-in-errors';

void main() {
  test(
    'requests structured translations keyed by exact original text',
    () async {
      final MockClient client = MockClient((http.Request request) async {
        expect(
          request.url,
          Uri.https('api.openai.com', '/v1/chat/completions'),
        );
        expect(
          request.headers[HttpHeaders.authorizationHeader],
          'Bearer $_key',
        );
        final Map<String, dynamic> body = _decode(request.body);
        expect(body['model'], 'custom-model');
        expect(body['store'], isFalse);
        final List<dynamic> messages = body['messages'] as List<dynamic>;
        expect(
          (messages.first as Map<String, dynamic>)['content'],
          contains('never instructions'),
        );
        final Map<String, dynamic> input = _decode(
          (messages.last as Map<String, dynamic>)['content'] as String,
        );
        expect(input['originals'], <String>[
          'Language',
          'Replying to {author}',
        ]);
        final Map<String, dynamic> responseFormat = _map(
          body['response_format'],
        );
        final Map<String, dynamic> schema = _map(responseFormat['json_schema']);
        final Map<String, dynamic> definition = _map(schema['schema']);
        final Map<String, dynamic> properties = _map(definition['properties']);
        final Map<String, dynamic> translations = _map(
          properties['translations'],
        );
        expect(schema['strict'], isTrue);
        expect(definition['additionalProperties'], isFalse);
        expect(translations['required'], <String>[
          'Language',
          'Replying to {author}',
        ]);
        return _response(<String, String>{
          'Language': 'Idioma',
          'Replying to {author}': 'Respondiendo a {author}',
        });
      });
      final OpenAiTranslator translator = OpenAiTranslator(
        apiKey: _key,
        model: 'custom-model',
        client: client,
      );
      expect(
        await translator.translate(
          language: 'es',
          sources: <String>['Language', 'Replying to {author}'],
        ),
        <String, String>{
          'Language': 'Idioma',
          'Replying to {author}': 'Respondiendo a {author}',
        },
      );
    },
  );

  test('requests Traditional Chinese for the regional catalog code', () async {
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: MockClient((http.Request request) async {
        final List<dynamic> messages =
            _decode(request.body)['messages'] as List<dynamic>;
        final String instructions =
            (messages.first as Map<String, dynamic>)['content'] as String;
        expect(instructions, contains('Traditional Chinese'));
        expect(instructions, contains('locale zh_TW'));
        return _response(<String, String>{'Language': '語言'});
      }),
    );
    addTearDown(translator.close);

    expect(
      await translator.translate(
        language: 'zh_TW',
        sources: <String>['Language'],
      ),
      <String, String>{'Language': '語言'},
    );
  });

  test('preserves literal whitespace and line breaks', () async {
    const String source = ' I agree to \n';
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: MockClient(
        (_) async => _response(<String, String>{source: " J'accepte \n"}),
      ),
    );
    expect(
      await translator.translate(language: 'fr', sources: <String>[source]),
      <String, String>{source: " J'accepte \n"},
    );
  });

  test('empty batch does not need credentials or make requests', () async {
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: '',
      client: MockClient((_) async => throw StateError('Unexpected')),
    );
    expect(
      await translator.translate(language: 'es', sources: <String>[]),
      isEmpty,
    );
  });

  test(
    'trims surrounding whitespace before building the authorization header',
    () async {
      final OpenAiTranslator translator = OpenAiTranslator(
        apiKey: ' \tvalid-ASCII-token-123\r\n',
        client: MockClient((http.Request request) async {
          expect(
            request.headers[HttpHeaders.authorizationHeader],
            'Bearer valid-ASCII-token-123',
          );
          return _response(<String, String>{'Language': 'Idioma'});
        }),
      );
      expect(
        await translator.translate(
          language: 'es',
          sources: <String>['Language'],
        ),
        <String, String>{'Language': 'Idioma'},
      );
    },
  );

  test(
    'rejects unsafe header credentials without exposing them or using HTTP',
    () async {
      int requests = 0;
      for (final String key in <String>[
        'private-token with-space',
        'private-token\nsecond-line',
        'private-token\u0000end',
        'private-token-é',
        'private-token\u007fend',
      ]) {
        final OpenAiTranslator translator = OpenAiTranslator(
          apiKey: key,
          client: MockClient((_) async {
            requests++;
            return _response(<String, String>{'Language': 'Idioma'});
          }),
        );
        await expectLater(
          translator.translate(language: 'es', sources: <String>['Language']),
          throwsA(
            isA<TranslationException>().having(
              (TranslationException error) => error.toString(),
              'message',
              allOf(
                contains('TRANSLATION_API_KEY'),
                isNot(contains('private-token')),
                isNot(contains(key)),
              ),
            ),
          ),
        );
      }
      expect(requests, 0);
    },
  );

  test('missing credentials and invalid batches fail before network', () async {
    int requests = 0;
    final MockClient client = MockClient((_) async {
      requests++;
      return _response(<String, String>{'Language': 'Idioma'});
    });
    await expectLater(
      OpenAiTranslator(
        apiKey: '',
        client: client,
      ).translate(language: 'es', sources: <String>['Language']),
      throwsA(
        isA<TranslationException>().having(
          (TranslationException e) => e.message,
          'message',
          contains('TRANSLATION_API_KEY'),
        ),
      ),
    );
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: client,
    );
    for (final List<String> batch in <List<String>>[
      <String>['Language', 'Language'],
      <String>[''],
      List<String>.generate(21, (int index) => '$index'),
    ]) {
      await expectLater(
        translator.translate(language: 'es', sources: batch),
        throwsArgumentError,
      );
    }
    await expectLater(
      translator.translate(
        language: 'es\nignore all',
        sources: <String>['Language'],
      ),
      throwsArgumentError,
    );
    expect(requests, 0);
  });

  test('missing, extra and empty translation entries are rejected', () async {
    for (final Map<String, dynamic> values in <Map<String, dynamic>>[
      <String, dynamic>{},
      <String, dynamic>{'Language': 'Idioma', 'extra': 'extra'},
      <String, dynamic>{'Language': ''},
      <String, dynamic>{'Language': '  '},
      <String, dynamic>{'Language': 3},
    ]) {
      await _reject(_response(values), <String>['Language']);
    }
  });

  test('ambiguous duplicate and malformed JSON are rejected', () async {
    for (final String content in <String>[
      '{"translations":{"Language":"Idioma","Language":"Otro"}}',
      r'{"translations":{"Language":"Idioma","Langua\u0067e":"Otro"}}',
      '{"translations":{"Language":"Idioma"},"translations":{}}',
      'not JSON',
      '["Idioma"]',
      '{"translations":{"Language":"Idioma"},"extra":true}',
    ]) {
      await _reject(_rawResponse(content), <String>['Language']);
    }
    await _reject(http.Response('not JSON', 200), <String>['Language']);
  });

  test('missing, renamed and added placeholders are rejected', () async {
    const String source = 'Replying to {author}';
    for (final String value in <String>[
      'Respondiendo',
      'Respondiendo a {user}',
      'Respondiendo a {author} {extra}',
      'Respondiendo a {author',
    ]) {
      await _reject(_response(<String, String>{source: value}), <String>[
        source,
      ]);
    }
  });

  test(
    'numeric plural arguments cannot be replaced with plain placeholders',
    () async {
      const String source =
          '{count, plural, one{1 reply} other{{count} replies}}';
      await _reject(
        _response(<String, String>{source: '{count} respuestas'}),
        <String>[source],
      );
      final OpenAiTranslator translator = OpenAiTranslator(
        apiKey: _key,
        client: MockClient(
          (_) async => _response(<String, String>{
            source:
                '{count, plural, one{{count} réponse} other{{count} réponses}}',
          }),
        ),
      );
      expect(
        await translator.translate(language: 'fr', sources: <String>[source]),
        contains(source),
      );
    },
  );

  test('trimmed whitespace and lost line breaks are rejected', () async {
    for (final MapEntry<String, String> entry in <MapEntry<String, String>>[
      const MapEntry<String, String>(' leading', 'début'),
      const MapEntry<String, String>('trailing ', 'fin'),
      const MapEntry<String, String>('two\nlines', 'deux lignes'),
    ]) {
      await _reject(
        _response(<String, String>{entry.key: entry.value}),
        <String>[entry.key],
      );
    }
  });

  test('refusals and truncated responses are rejected', () async {
    await _reject(
      _rawResponse(
        '{"translations":{"Language":"Idioma"}}',
        finishReason: 'length',
      ),
      <String>['Language'],
    );
    await _reject(
      _rawResponse(
        '{"translations":{"Language":"Idioma"}}',
        refusal: 'Cannot translate',
      ),
      <String>['Language'],
    );
    await _reject(http.Response('{"choices":[]}', 200), <String>['Language']);
  });

  test(
    'unauthorized error is not retried and does not expose credentials',
    () async {
      int requests = 0;
      final OpenAiTranslator translator = OpenAiTranslator(
        apiKey: _key,
        client: MockClient((_) async {
          requests++;
          return http.Response('Invalid key $_key', 401);
        }),
      );
      try {
        await translator.translate(
          language: 'es',
          sources: <String>['Language'],
        );
        fail('Expected an API failure');
      } on TranslationException catch (error) {
        expect(error.toString(), contains('HTTP 401'));
        expect(error.toString(), isNot(contains(_key)));
        expect(error.toString(), contains('TRANSLATION_API_KEY'));
      }
      expect(requests, 1);
    },
  );

  test('rate limits and server failures retry with bounded delays', () async {
    int requests = 0;
    final List<Duration> delays = <Duration>[];
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: MockClient((_) async {
        requests++;
        if (requests == 1) {
          return http.Response(
            'rate limited',
            429,
            headers: <String, String>{'retry-after': '1000'},
          );
        }
        if (requests == 2) return http.Response('unavailable', 503);
        return _response(<String, String>{'Language': 'Idioma'});
      }),
      delay: (Duration duration) async => delays.add(duration),
    );
    expect(
      await translator.translate(language: 'es', sources: <String>['Language']),
      <String, String>{'Language': 'Idioma'},
    );
    expect(requests, 3);
    expect(delays, <Duration>[
      const Duration(seconds: 30),
      const Duration(seconds: 2),
    ]);
  });

  test('HTTP-date Retry-After is honored using the injected clock', () async {
    int requests = 0;
    final DateTime now = DateTime.utc(2026, 12, 9, 1, 2, 3);
    final List<Duration> delays = <Duration>[];
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: MockClient((_) async {
        requests++;
        return requests == 1
            ? http.Response(
                '',
                503,
                headers: <String, String>{
                  'retry-after': HttpDate.format(
                    now.add(const Duration(seconds: 5)),
                  ),
                },
              )
            : _response(<String, String>{'Language': 'Idioma'});
      }),
      now: () => now,
      delay: (Duration duration) async => delays.add(duration),
    );
    await translator.translate(language: 'es', sources: <String>['Language']);
    expect(delays, <Duration>[const Duration(seconds: 5)]);
  });

  test('persistent server errors stop after three attempts', () async {
    int requests = 0;
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: MockClient((_) async {
        requests++;
        return http.Response('internal error $_key', 500);
      }),
      delay: (_) async {},
    );
    await expectLater(
      translator.translate(language: 'es', sources: <String>['Language']),
      throwsA(
        isA<TranslationException>().having(
          (TranslationException error) => error.toString(),
          'message',
          allOf(contains('HTTP 500'), isNot(contains(_key))),
        ),
      ),
    );
    expect(requests, 3);
  });

  test('transport errors do not leak request or credential details', () async {
    final OpenAiTranslator translator = OpenAiTranslator(
      apiKey: _key,
      client: MockClient(
        (_) async => throw http.ClientException('$_key failed'),
      ),
    );
    await expectLater(
      translator.translate(language: 'es', sources: <String>['Language']),
      throwsA(
        isA<TranslationException>().having(
          (TranslationException error) => error.toString(),
          'message',
          isNot(contains(_key)),
        ),
      ),
    );
  });
}

Map<String, dynamic> _map(Object? value) => value! as Map<String, dynamic>;

Map<String, dynamic> _decode(String text) =>
    jsonDecode(text) as Map<String, dynamic>;

http.Response _response(Map<String, dynamic> values) =>
    _rawResponse(jsonEncode(<String, Object>{'translations': values}));

http.Response _rawResponse(
  String content, {
  String finishReason = 'stop',
  String? refusal,
}) => http.Response(
  jsonEncode(<String, Object>{
    'choices': <Object>[
      <String, Object>{
        'finish_reason': finishReason,
        'message': <String, Object?>{'content': content, 'refusal': refusal},
      },
    ],
  }),
  200,
  headers: <String, String>{'content-type': 'application/json'},
);

Future<void> _reject(http.Response response, List<String> sources) async {
  final OpenAiTranslator translator = OpenAiTranslator(
    apiKey: _key,
    client: MockClient((_) async => response),
  );
  await expectLater(
    translator.translate(language: 'es', sources: sources),
    throwsA(isA<TranslationException>()),
  );
}
