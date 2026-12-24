import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/changelog_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logger/logger.dart';

import '../mocks/mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const String tag = 'release/v6.0.0';

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
  });
  tearDown(locator.reset);

  Future<DateTime?> fetch(MockClientHandler handler) => http.runWithClient(
    () => ChangelogRepository(rootBundle).fetchPublishedAt(tag),
    () => MockClient(handler),
  );

  http.Response release({
    String name = tag,
    bool draft = false,
    String? date = '2026-10-11T00:19:28Z',
    int status = 200,
  }) => http.Response(
    jsonEncode(<String, Object?>{
      'tag_name': name,
      'draft': draft,
      'published_at': date,
    }),
    status,
  );

  test('requests the exact tag and returns its UTC publication date', () async {
    late final http.Request request;
    final DateTime? date = await fetch((http.Request value) async {
      request = value;
      return release();
    });
    expect(request.method, 'GET');
    expect(
      request.url.toString(),
      'https://api.github.com/repos/Livinglist/Hacki/releases/tags/'
      'release%2Fv6.0.0',
    );
    expect(date, DateTime.utc(2026, 10, 11, 0, 19, 28));
  });

  for (final (String, http.Response) invalid in <(String, http.Response)>[
    ('a different tag', release(name: 'v6.0.0')),
    ('a draft', release(draft: true)),
    ('a missing date', release(date: null)),
    ('an invalid date', release(date: 'invalid')),
    ('an HTTP error', release(status: 404)),
    ('malformed JSON', http.Response('{', 200)),
  ]) {
    test('returns no publication date for ${invalid.$1}', () async {
      expect(await fetch((_) async => invalid.$2), isNull);
    });
  }

  test('returns no publication date when offline', () async {
    expect(
      await fetch((_) async => throw http.ClientException('offline')),
      isNull,
    );
  });
}
