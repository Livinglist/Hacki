import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mocks.dart';

/// Exercises form reads, session recovery and confirmation of each write.
void main() {
  // Different values make a retry with the old session observable.
  const String cookie = 'user=alice&session';
  const String renewedCookie = 'user=alice&renewed';
  // Minimal forms isolate the hidden fields required for each action.
  const String commentForm = '''
    <form action="comment" method="post">
      <input type="hidden" name="parent" value="42">
      <input type="hidden" name="goto" value="item?id=42">
      <input type="hidden" name="hmac" value="token">
    </form>
  ''';
  const String editForm = '''
    <form action="/xedit" method="post">
      <input type="hidden" name="id" value="42">
      <input type="hidden" name="hmac" value="edit">
      <textarea name="text">Original</textarea>
    </form>
  ''';
  late Dio dio;
  late MockAuthRepository auth;
  late PostRepository repository;
  // Retain the request order to detect duplicate writes after a challenge.
  late List<RequestOptions> requests;
  // A redirect back to the editor lets the test serve a different saved form.
  late String form;
  String? formAfterPost;
  // A null destination simulates a response without a success redirect.
  late String? redirect;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    auth = MockAuthRepository();
    when(auth.sessionCookie).thenAnswer((_) async => cookie);
    when(auth.savedSessionCookie).thenAnswer((_) async => cookie);
    when(() => auth.renewSession(cookie)).thenAnswer((_) async => null);
    when(() => auth.invalidateSession(any())).thenAnswer((_) async {});
    form = commentForm;
    formAfterPost = null;
    redirect = '/item?id=42#43';
    requests = <RequestOptions>[];
    dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
          requests.add(options);
          final bool getForm = options.method == 'GET';
          if (!getForm) form = formAfterPost ?? form;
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

  // Check that the form read and the only write use the same HN session.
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
    form = editForm;
    redirect = '/item?id=42';
    expect(await repository.edit(id: 42, text: 'Changed'), isTrue);
    expectForm('edit?id=42', 'xedit', <String, dynamic>{
      'id': 42,
      'hmac': 'edit',
      'text': 'Changed',
    });
  });

  test('an edit can redirect to the comment within its thread', () async {
    form = editForm;
    redirect = 'item?id=12#42';
    expect(await repository.edit(id: 42, text: 'Changed'), isTrue);
    expect(requests, hasLength(2));
  });

  test('a return to the edit form confirms the saved text once', () async {
    form = editForm;
    redirect = '/edit?id=42';
    formAfterPost = editForm.replaceFirst('Original', 'A &amp; B');
    expect(await repository.edit(id: 42, text: 'A & B'), isTrue);
    expect(requests.map((RequestOptions r) => r.method), <String>[
      'GET',
      'POST',
      'GET',
    ]);
    expect(requests.last.uri, requests.first.uri);
    expect(requests.last.headers[HttpHeaders.cookieHeader], cookie);
    expect(requests.last.followRedirects, isFalse);
  });

  test(
    'compares line endings and trailing whitespace without changing the POST',
    () async {
      const String submitted = '  first\r\nsecond\rthird\nlast \t\r\n';
      form = editForm;
      redirect = '/edit?id=42';
      formAfterPost = editForm.replaceFirst(
        'Original',
        '  first\nsecond\nthird&#13;last\n\n',
      );

      expect(await repository.edit(id: 42, text: submitted), isTrue);
      final RequestOptions post = requests.singleWhere(
        (RequestOptions request) => request.method == 'POST',
      );
      expect(post.data, containsPair('text', submitted));
    },
  );

  test('keeps leading and internal whitespace significant in edits', () async {
    redirect = '/edit?id=42';
    for (final String saved in <String>[
      'first  line\n  second',
      '  first line\n  second',
      '  first  line\nsecond',
    ]) {
      form = editForm;
      formAfterPost = editForm.replaceFirst('Original', saved);
      expect(
        await repository.edit(id: 42, text: '  first  line\n  second\n'),
        isFalse,
        reason: saved,
      );
    }
  });

  test('a blank form cannot confirm a whitespace-only edit', () async {
    form = editForm;
    redirect = '/edit?id=42';
    formAfterPost = editForm.replaceFirst('Original', '');
    expect(await repository.edit(id: 42, text: '  \r\n'), isFalse);
  });

  test('an unchanged or invalid edit form does not confirm a save', () async {
    redirect = 'edit?id=42';
    final String changed = editForm.replaceFirst('Original', 'Changed');
    for (final String page in <String>[
      editForm,
      '<p class="error">Too long</p>$changed',
      changed.replaceFirst('value="42"', 'value="43"'),
      '<form><input type="password" name="pw"></form>',
    ]) {
      form = editForm;
      formAfterPost = page;
      expect(
        await repository.edit(id: 42, text: 'Changed'),
        isFalse,
        reason: page,
      );
      expect(
        requests.where((RequestOptions r) => r.method == 'POST'),
        hasLength(1),
      );
      requests.clear();
    }
  });

  test('rejects unrelated, failed and off-site edit redirects', () async {
    form = editForm;
    for (final String location in <String>[
      '/item?id=12',
      '/item?id=12#43',
      '/edit?id=43',
      '/edit?id=42&error=invalid',
      '/item?id=42&error=invalid',
      '/login',
      '/captcha',
      '/error',
      'https://example.com/edit?id=42',
    ]) {
      redirect = location;
      expect(
        await repository.edit(id: 42, text: 'Changed'),
        isFalse,
        reason: location,
      );
      expect(requests, hasLength(2));
      requests.clear();
    }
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

  test('a signed-out submission page never receives the draft', () async {
    // Captured from https://news.ycombinator.com/submitlink without cookies.
    form = await File(
      'test/fixtures/hn/signed_out_submitlink.html',
    ).readAsString();
    expect(await repository.submit(title: 'Draft'), isFalse);
    expect(requests.single.method, 'GET');
    verify(() => auth.renewSession(cookie)).called(1);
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

  test('reloads the reply form with a renewed session and token', () async {
    form = '<span class="pagetop"><a href="login">login</a></span>$form';
    when(() => auth.renewSession(cookie)).thenAnswer((_) async {
      form = commentForm.replaceFirst('token', 'fresh');
      return renewedCookie;
    });
    when(auth.savedSessionCookie).thenAnswer((_) async => renewedCookie);

    expect(await repository.comment(parentId: 42, text: 'Draft'), isTrue);
    expect(requests.map((RequestOptions r) => r.method), <String>[
      'GET',
      'GET',
      'POST',
    ]);
    expect(requests[1].uri, requests.first.uri);
    expect(
      requests.map((RequestOptions r) => r.headers[HttpHeaders.cookieHeader]),
      <String>[cookie, renewedCookie, renewedCookie],
    );
    expect(requests.last.data, containsPair('hmac', 'fresh'));
    verify(() => auth.renewSession(cookie)).called(1);
    verifyNever(() => auth.invalidateSession(any()));
  });

  test('stops after the renewed session also fails to load the form', () async {
    form = '<form><input type="password" name="pw"></form>';
    when(
      () => auth.renewSession(cookie),
    ).thenAnswer((_) async => renewedCookie);

    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests.map((RequestOptions r) => r.method), <String>[
      'GET',
      'GET',
    ]);
    verify(() => auth.renewSession(cookie)).called(1);
    verify(() => auth.invalidateSession(renewedCookie)).called(1);
  });

  test('a CAPTCHA on the login form skips renewal', () async {
    form =
        '<form><input name="pw" type="password"><input name="captcha"></form>';
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests.single.method, 'GET');
    verify(() => auth.invalidateSession(cookie)).called(1);
    verifyNever(() => auth.renewSession(any()));
  });

  test('does not post to a login form or an unrelated item', () async {
    form = '<form><input type="password" name="pw"></form>';
    expect(await repository.edit(id: 42, text: 'Draft'), isFalse);
    verify(() => auth.renewSession(cookie)).called(1);
    expect(requests.single.method, 'GET');
    form = commentForm;
    expect(await repository.comment(parentId: 1, text: 'Draft'), isFalse);
    expect(requests.map((RequestOptions r) => r.method), everyElement('GET'));
  });

  test('renews after a login redirect without resending the reply', () async {
    redirect = 'login?goto=item%3Fid%3D42';
    when(
      () => auth.renewSession(cookie),
    ).thenAnswer((_) async => renewedCookie);
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests.map((RequestOptions r) => r.method), <String>[
      'GET',
      'POST',
    ]);
    verify(() => auth.renewSession(cookie)).called(1);
    verifyNever(() => auth.invalidateSession(any()));
  });

  test('a CAPTCHA after posting skips renewal and replay', () async {
    redirect = '/captcha?goto=item%3Fid%3D42';
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    expect(requests.map((RequestOptions r) => r.method), <String>[
      'GET',
      'POST',
    ]);
    verify(() => auth.invalidateSession(cookie)).called(1);
    verifyNever(() => auth.renewSession(any()));
  });

  test('does not mistake errors or external redirects for a reply', () async {
    redirect = null;
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    redirect = 'https://example.com/item?id=42';
    expect(await repository.comment(parentId: 42, text: 'Draft'), isFalse);
    verifyNever(() => auth.invalidateSession(cookie));
    verifyNever(() => auth.renewSession(any()));
  });
}
