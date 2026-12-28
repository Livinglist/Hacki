import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mocks.dart';

void main() {
  const String cookie = 'user=alice&session';
  const String commentForm = '''
    <form action="comment" method="post">
      <input type="hidden" name="parent" value="42">
      <input type="hidden" name="goto" value="item?id=42">
      <input type="hidden" name="hmac" value="token">
    </form>
  ''';
  late Dio dio;
  late MockAuthRepository auth;
  late PostRepository repository;
  late List<RequestOptions> requests;
  late String form;
  late String? redirect;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    auth = MockAuthRepository();
    when(auth.sessionCookie).thenAnswer((_) async => cookie);
    when(auth.savedSessionCookie).thenAnswer((_) async => cookie);
    when(() => auth.invalidateSession(cookie)).thenAnswer((_) async {});
    form = commentForm;
    redirect = '/item?id=42#43';
    requests = <RequestOptions>[];
    dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
          requests.add(options);
          final bool getForm = options.method == 'GET';
          final String? location = getForm ? null : redirect;
          handler.resolve(
            Response<String>(
              requestOptions: options,
              data: getForm ? form : '',
              statusCode: location == null ? HttpStatus.ok : HttpStatus.found,
              headers: Headers.fromMap(<String, List<String>>{
                if (location != null)
                  HttpHeaders.locationHeader: <String>[location],
              }),
            ),
          );
        },
      ),
    );
    repository = PostRepository(dio: dio, authRepository: auth);
  });

  tearDown(() async {
    dio.close(force: true);
    await locator.reset();
  });

  void expectForm(String page, String action, Map<String, dynamic> fields) {
    expect(requests, hasLength(2));
    for (final RequestOptions request in requests) {
      expect(request.uri.origin, 'https://news.ycombinator.com');
      expect(request.headers[HttpHeaders.cookieHeader], cookie);
      expect(request.followRedirects, isFalse);
    }
    expect(requests.first.method, 'GET');
    expect(requests.first.uri.toString(), 'https://news.ycombinator.com/$page');
    expect(requests.last.method, 'POST');
    expect(requests.last.uri.path, '/$action');
    expect(requests.last.contentType, Headers.formUrlEncodedContentType);
    expect(requests.last.data, fields);
  }

  test('replies using the item form and the same session', () async {
    expect(await repository.comment(parentId: 42, text: 'A & B'), isTrue);
    expectForm('item?id=42', 'comment', <String, dynamic>{
      'parent': 42,
      'goto': 'item?id=42',
      'hmac': 'token',
      'text': 'A & B',
    });
  });

  test('edits without needing a new Set-Cookie header', () async {
    form = '''
      <form action="/xedit">
        <input type="hidden" name="hmac" value="edit">
      </form>
    ''';
    expect(await repository.edit(id: 42, text: 'Changed'), isTrue);
    expectForm('edit?id=42', 'xedit', <String, dynamic>{
      'id': 42,
      'hmac': 'edit',
      'text': 'Changed',
    });
  });

  test('submits using the session and submission form tokens', () async {
    form = '''
      <form action="r">
        <input type="hidden" name="fnid" value="id">
        <input type="hidden" name="fnop" value="op">
      </form>
    ''';
    redirect = '/newest';
    expect(await repository.submit(title: 'Ask HN', text: 'Why?'), isTrue);
    expectForm('submitlink', 'r', <String, dynamic>{
      'fnid': 'id',
      'fnop': 'op',
      'title': 'Ask HN',
      'text': 'Why?',
      'url': null,
    });
  });

  test('makes no requests without a session', () async {
    when(auth.sessionCookie).thenAnswer((_) async => null);
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests, isEmpty);
  });

  test('does not send a reply after switching accounts', () async {
    when(auth.savedSessionCookie).thenAnswer((_) async => 'user=bob&session');
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests.single.method, 'GET');
  });

  test('discards a rejected session even if a reply form exists', () async {
    form = '<span class="pagetop"><a href="login">login</a></span>$form';
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests, hasLength(1));
    verify(() => auth.invalidateSession(cookie)).called(1);
  });

  test('does not post to a login form or an unrelated item', () async {
    form = '<form><input type="password" name="pw"></form>';
    expect(await repository.edit(id: 42, text: 'Draft'), isFalse);
    verify(() => auth.invalidateSession(cookie)).called(1);
    form = commentForm;
    expect(await repository.comment(parentId: 1, text: 'Draft'), isFalse);
    expect(requests.map((RequestOptions r) => r.method), everyElement('GET'));
  });

  test('a redirect to login during posting expires the session', () async {
    redirect = 'login?goto=item%3Fid%3D42';
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    verify(() => auth.invalidateSession(cookie)).called(1);
  });

  test('does not mistake errors or external redirects for a reply', () async {
    redirect = null;
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    redirect = 'https://example.com/item?id=42';
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    verifyNever(() => auth.invalidateSession(cookie));
  });
}
