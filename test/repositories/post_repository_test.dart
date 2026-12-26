import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mocks.dart';

void main() {
  late Dio dio;
  late PostRepository repository;
  late RemoteConfigState config;
  late String form;
  late List<RequestOptions> requests;

  setUp(() {
    final MockPreferenceRepository preferences = MockPreferenceRepository();
    when(() => preferences.username).thenAnswer((_) async => 'alice');
    when(() => preferences.password).thenAnswer((_) async => 'password');
    requests = <RequestOptions>[];
    dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
          requests.add(options);
          if (options.responseType == ResponseType.bytes) {
            handler.resolve(
              Response<List<int>>(
                requestOptions: options,
                data: utf8.encode(form),
                statusCode: HttpStatus.ok,
              ),
            );
            return;
          }
          handler.resolve(
            Response<void>(
              requestOptions: options,
              statusCode: HttpStatus.found,
              headers: Headers.fromMap(<String, List<String>>{
                HttpHeaders.locationHeader: <String>['/newest'],
              }),
            ),
          );
        },
      ),
    );
    config = const RemoteConfigState.init();
    repository = PostRepository(
      dio: dio,
      storageRepository: preferences,
      remoteConfig: () => config,
    );
  });

  tearDown(() => dio.close(force: true));

  test('submits with the configured form and input selectors', () async {
    config = const RemoteConfigState(
      data: <String, dynamic>{
        'formSelector': 'form.post',
        'hiddenInputSelector': 'input.token',
      },
    );
    form = '''
      <form><input class="token" name="fnid" value="wrong"></form>
      <form class="post" action="https://example.com/">
        <input class="token" name="fnid" value="123">
        <input class="token" name="fnop" value="submit">
        <input type="hidden" name="fnid" value="wrong">
      </form>
    ''';

    expect(await repository.submit(title: 'Ask HN', text: 'Question'), isTrue);
    expect(requests.last.uri.toString(), 'https://news.ycombinator.com/r');
    expect(requests.last.data, containsPair('fnid', '123'));
    expect(requests.last.data, containsPair('fnop', 'submit'));
  });

  test('extracts the edit token with the default selectors', () async {
    form = '<form><input type="hidden" name="hmac" value="abc"></form>';

    expect(await repository.edit(id: 42, text: 'Updated'), isTrue);
    expect(requests.last.uri.path, '/xedit');
    expect(requests.last.data, containsPair('hmac', 'abc'));
  });

  test(
    'stops before posting if the form or required fields are missing',
    () async {
      form = '<p>Please log in</p>';
      expect(await repository.edit(id: 42, text: 'Updated'), isFalse);
      form = '''
        <form>
          <input type="hidden" name="fnid" value="123">
          <input type="hidden" name="fnop">
          <input type="hidden" value="abc">
        </form>
      ''';
      expect(
        await repository.submit(title: 'Ask HN', text: 'Question'),
        isFalse,
      );
      expect(await repository.edit(id: 42, text: 'Updated'), isFalse);
      expect(requests, hasLength(3));
    },
  );
}
