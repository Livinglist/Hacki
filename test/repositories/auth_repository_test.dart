import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mocks/mocks.dart';

class _Request {
  _Request(this.options, this.body);

  final RequestOptions options;
  final Map<String, String> body;

  Uri get uri => options.uri;
}

class _HackerNewsAdapter implements HttpClientAdapter {
  final List<_Request> requests = <_Request>[];
  final List<String> itemPages = <String>[];
  int statusCode = HttpStatus.found;

  /// The redirect after an item action. Login always redirects to news.
  String location = 'item?id=42';

  /// The front page used to verify which account owns a web session.
  String news =
      '<span class="pagetop"><a id="me" href="user?id=alice">alice</a></span>';
  List<String> cookies = <String>[
    'user=alice&0123abcd; Expires=Wed, 15 Dec 2027 00:00:00 GMT; HttpOnly',
  ];

  /// Records each request and serves item pages in the order supplied.
  ///
  /// Separate responses let tests check which steps repeat after renewal.
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final BytesBuilder bytes = BytesBuilder();
    await requestStream?.forEach(bytes.add);
    requests.add(
      _Request(options, Uri.splitQueryString(utf8.decode(bytes.toBytes()))),
    );
    if (options.uri.path == '/news') {
      return ResponseBody.fromString(news, HttpStatus.ok);
    }
    if (options.uri.path == '/item') {
      return ResponseBody.fromString(itemPages.removeAt(0), HttpStatus.ok);
    }
    return ResponseBody.fromString(
      '',
      statusCode,
      headers: <String, List<String>>{
        if (statusCode == HttpStatus.found) ...<String, List<String>>{
          HttpHeaders.locationHeader: <String>[
            if (options.uri.path == '/login') 'news' else location,
          ],
          HttpHeaders.setCookieHeader: cookies,
        },
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Checks session persistence and authenticated actions with simulated HTTP.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockPreferenceRepository preferenceRepository;
  late _HackerNewsAdapter adapter;
  late Dio dio;
  late AuthRepository repository;
  String? username;
  String? password;

  /// What the device keeps between launches.
  ({String username, String cookie})? saved;

  /// The app after a restart: nothing in memory, the same device storage.
  AuthRepository relaunch() =>
      AuthRepository(dio: dio, preferenceRepository: preferenceRepository);

  setUp(() {
    saved = null;
    locator.registerSingleton<Logger>(MockLogger());
    username = 'alice';
    password = 'hunter2';
    preferenceRepository = MockPreferenceRepository();
    when(() => preferenceRepository.username).thenAnswer((_) async => username);
    when(() => preferenceRepository.password).thenAnswer((_) async => password);
    when(preferenceRepository.removeAuth).thenAnswer((_) async {
      username = null;
      password = null;
      saved = null;
    });
    when(
      () =>
          preferenceRepository.sessionCookie(username: any(named: 'username')),
    ).thenAnswer(
      (Invocation invocation) async =>
          saved?.username == invocation.namedArguments[#username]
          ? saved?.cookie
          : null,
    );
    when(
      () => preferenceRepository.setSessionCookie(
        username: any(named: 'username'),
        cookie: any(named: 'cookie'),
      ),
    ).thenAnswer((Invocation invocation) async {
      saved = (
        username: invocation.namedArguments[#username] as String,
        cookie: invocation.namedArguments[#cookie] as String,
      );
    });
    when(
      preferenceRepository.removeSessionCookie,
    ).thenAnswer((_) async => saved = null);
    when(
      () => preferenceRepository.setAuth(
        username: any(named: 'username'),
        cookie: any(named: 'cookie'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((Invocation invocation) async {
      final String account = invocation.namedArguments[#username] as String;
      final String? suppliedPassword =
          invocation.namedArguments[#password] as String?;
      if (account != username || suppliedPassword != null) {
        password = suppliedPassword;
      }
      username = account;
      saved = (
        username: account,
        cookie: invocation.namedArguments[#cookie] as String,
      );
    });
    adapter = _HackerNewsAdapter();
    dio = Dio()..httpClientAdapter = adapter;
    repository = AuthRepository(
      dio: dio,
      preferenceRepository: preferenceRepository,
    );
  });

  tearDown(() async {
    dio.close(force: true);
    await locator.reset();
  });

  group('sessionCookie', () {
    test('logs in and returns only the session cookie pair', () async {
      adapter.cookies = <String>['tracking=1; Path=/', ...adapter.cookies];

      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(adapter.requests.single.uri.path, '/login');
      expect(adapter.requests.single.uri.host, 'news.ycombinator.com');
      expect(adapter.requests.single.body, <String, String>{
        'acct': 'alice',
        'pw': 'hunter2',
        'goto': 'news',
      });
    });

    test('sends the password once for concurrent actions', () async {
      final List<String?> sessions = await Future.wait(<Future<String?>>[
        repository.sessionCookie(),
        repository.sessionCookie(),
      ]);
      sessions.add(await repository.sessionCookie());

      expect(sessions, everyElement('user=alice&0123abcd'));
      expect(adapter.requests, hasLength(1));
    });

    test('does not ask anything when no one is logged in', () async {
      username = null;
      password = null;

      expect(await repository.sessionCookie(), isNull);
      expect(adapter.requests, isEmpty);
    });

    test('does not hammer the login after it was refused', () async {
      adapter.statusCode = HttpStatus.ok;

      expect(await repository.sessionCookie(), isNull);
      expect(await repository.sessionCookie(), isNull);
      expect(adapter.requests, hasLength(1));
    });

    test('a login without a session cookie grants no session', () async {
      adapter.cookies = <String>['tracking=1; Path=/'];

      expect(await repository.sessionCookie(), isNull);
    });

    test('logging out forgets the session', () async {
      expect(await repository.sessionCookie(), isNotNull);

      await repository.logout();
      expect(await repository.sessionCookie(), isNull);
      expect(adapter.requests, hasLength(1));

      username = 'bob';
      password = 'correct horse';
      adapter.cookies = <String>['user=bob&4567ef; Path=/'];

      expect(await repository.sessionCookie(), 'user=bob&4567ef');
      expect(adapter.requests, hasLength(2));
    });
  });

  group('saved session', () {
    test('a later launch reuses the session without logging in', () async {
      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(saved, (username: 'alice', cookie: 'user=alice&0123abcd'));

      for (int launch = 0; launch < 3; launch++) {
        expect(await relaunch().sessionCookie(), 'user=alice&0123abcd');
      }
      expect(adapter.requests, hasLength(1));
    });

    test('a session saved for another account is not used', () async {
      saved = (username: 'bob', cookie: 'user=bob&4567ef');

      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(adapter.requests, hasLength(1));
      expect(saved?.username, 'alice');
    });

    test('an expired saved session is replaced by logging in once', () async {
      saved = (username: 'alice', cookie: 'user=alice&expired');
      expect(await repository.sessionCookie(), 'user=alice&expired');
      expect(adapter.requests, isEmpty);

      await repository.invalidateSession('user=alice&expired');
      expect(saved, isNull);

      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(adapter.requests, hasLength(1));
      expect(saved?.cookie, 'user=alice&0123abcd');
    });

    test('a new session that is rejected is not asked for again', () async {
      final String? session = await repository.sessionCookie();
      await repository.invalidateSession(session!);

      expect(await repository.sessionCookie(), isNull);
      expect(await repository.sessionCookie(), isNull);
      expect(adapter.requests, hasLength(1));
    });

    test(
      'reporting a session that is no longer used changes nothing',
      () async {
        expect(await repository.sessionCookie(), 'user=alice&0123abcd');

        await repository.invalidateSession('user=alice&older');

        expect(await repository.sessionCookie(), 'user=alice&0123abcd');
        expect(saved?.cookie, 'user=alice&0123abcd');
        expect(adapter.requests, hasLength(1));
      },
    );

    test('a failure of the device storage does not cost the session', () async {
      when(
        () => preferenceRepository.sessionCookie(
          username: any(named: 'username'),
        ),
      ).thenThrow(Exception('keystore'));
      when(
        () => preferenceRepository.setSessionCookie(
          username: any(named: 'username'),
          cookie: any(named: 'cookie'),
        ),
      ).thenThrow(Exception('keystore'));

      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(await repository.sessionCookie(), 'user=alice&0123abcd');
      expect(adapter.requests, hasLength(1));
    });

    test(
      'logging out clears the session and login saves the new one',
      () async {
        await repository.sessionCookie();
        expect(saved, isNotNull);

        await repository.logout();
        expect(saved, isNull);

        saved = (username: 'bob', cookie: 'user=bob&stale');
        adapter.cookies = <String>['user=bob&fresh; HttpOnly'];
        expect(
          await repository.login(username: 'bob', password: 'correct horse'),
          isTrue,
        );
        expect(saved, (username: 'bob', cookie: 'user=bob&fresh'));
        expect(password, 'correct horse');
        clearInteractions(preferenceRepository);
        expect(await repository.savedSessionCookie(), 'user=bob&fresh');
        expect(await relaunch().sessionCookie(), 'user=bob&fresh');
        verifyNever(() => preferenceRepository.password);
        expect(adapter.requests, hasLength(2));
      },
    );
  });

  group('native login', () {
    late PreferenceRepository prefs;

    // Recreate both repositories to exercise the secure storage format.
    AuthRepository restart() =>
        AuthRepository(dio: dio, preferenceRepository: PreferenceRepository());

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      repository = restart();
      expect(await repository.login(username: 'alice', password: 'pw'), isTrue);
      prefs = PreferenceRepository();
    });

    test('saves the password and reuses the cookie after restart', () async {
      expect(await prefs.username, 'alice');
      expect(await prefs.password, 'pw');
      expect(
        await prefs.sessionCookie(username: 'alice'),
        'user=alice&0123abcd',
      );
      expect(await restart().sessionCookie(), 'user=alice&0123abcd');
      expect(adapter.requests.single.uri.path, '/login');
    });

    test('restores a missing cookie with the saved password', () async {
      await prefs.removeSessionCookie();
      adapter.cookies = <String>['user=alice&new; HttpOnly'];
      final AuthRepository next = restart();
      expect(await next.savedSessionCookie(), isNull);
      expect(await next.sessionCookie(), 'user=alice&new');
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.last.body['pw'], 'pw');
      expect(await prefs.sessionCookie(username: 'alice'), 'user=alice&new');
    });

    test('renews an expired cookie before sending the vote once', () async {
      adapter
        ..location = 'item?id=8863'
        ..cookies = <String>['user=alice&renewed; HttpOnly']
        ..itemPages.addAll(<String>[
          await File('test/fixtures/hn/signed_out_item.html').readAsString(),
          '<a href="vote?id=8863&amp;how=up&amp;auth=fresh">up</a>',
        ])
        ..requests.clear();
      expect(await restart().upvote(id: 8863, upvote: true), isTrue);
      expect(
        adapter.requests.map((_Request request) => request.uri.path),
        <String>['/item', '/login', '/item', '/vote'],
      );
      expect(adapter.requests[1].body['pw'], 'pw');
      expect(adapter.requests.last.uri.queryParameters['auth'], 'fresh');
      expect(
        adapter.requests.last.options.headers[HttpHeaders.cookieHeader],
        'user=alice&renewed',
      );
      expect(await prefs.password, 'pw');
      expect(await restart().sessionCookie(), 'user=alice&renewed');
    });

    test('a rejected renewal offers web login without a retry loop', () async {
      adapter.itemPages.add('<input type="password" name="pw">');
      adapter.statusCode = HttpStatus.ok;
      final Future<String> prompt = repository.loginRequired.first;
      expect(await repository.upvote(id: 42, upvote: true), isFalse);
      expect(await prompt, 'alice');
      expect(await repository.savedSessionCookie(), isNull);
      expect(await repository.sessionCookie(), isNull);
      expect(
        adapter.requests.map((_Request request) => request.uri.path),
        <String>['/login', '/item', '/login'],
      );
    });

    test('never replays a vote rejected after submission', () async {
      adapter.itemPages.add(
        '<a href="vote?id=42&amp;how=up&amp;auth=x">up</a>',
      );
      adapter
        ..location = '/login?goto=item'
        ..cookies = <String>['user=alice&renewed; HttpOnly'];
      expect(await repository.upvote(id: 42, upvote: true), isFalse);
      expect(
        adapter.requests.map((_Request request) => request.uri.path),
        <String>['/login', '/item', '/vote', '/login'],
      );
      expect(await repository.savedSessionCookie(), 'user=alice&renewed');
    });

    test('web reauthentication preserves native session recovery', () async {
      await prefs.removeSessionCookie();
      expect(
        await restart().loginWithCookie(
          'user=alice&web',
          expectedUser: 'alice',
        ),
        'alice',
      );
      expect(await prefs.password, 'pw');
      final AuthRepository next = restart();
      expect(await next.sessionCookie(), 'user=alice&web');
      expect(adapter.requests, hasLength(2));

      adapter.cookies = <String>['user=alice&renewed; HttpOnly'];
      expect(await next.renewSession('user=alice&web'), 'user=alice&renewed');
      expect(adapter.requests.last.uri.path, '/login');
      expect(adapter.requests.last.body['pw'], 'pw');
    });

    test('a mismatched web login leaves saved credentials intact', () async {
      adapter.news =
          '<span class="pagetop"><a href="user?id=bob">bob</a></span>';
      expect(
        await repository.loginWithCookie('user=bob&web', expectedUser: 'alice'),
        isNull,
      );
      expect(await prefs.username, 'alice');
      expect(await prefs.password, 'pw');
      expect(await restart().sessionCookie(), 'user=alice&0123abcd');
    });

    test('logout clears the username, password and cookie', () async {
      await repository.logout();
      expect(await prefs.username, isNull);
      expect(await prefs.password, isNull);
      expect(await prefs.sessionCookie(username: 'alice'), isNull);
      expect(await restart().sessionCookie(), isNull);
      expect(adapter.requests, hasLength(1));
    });
  });

  group('interactive login', () {
    test('replaces old credentials and clears the session on logout', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'username': 'old',
        'password': 'password',
      });
      final AuthRepository first = AuthRepository(
        dio: dio,
        preferenceRepository: PreferenceRepository(),
      );
      expect(await first.loginWithCookie('user=alice&fresh'), 'alice');
      final PreferenceRepository prefs = PreferenceRepository();
      expect(await prefs.username, 'alice');
      expect(await prefs.password, isNull);
      expect(await prefs.sessionCookie(username: 'old'), isNull);
      final AuthRepository next = AuthRepository(
        dio: dio,
        preferenceRepository: prefs,
      );
      expect(await next.savedSessionCookie(), 'user=alice&fresh');
      await next.logout();
      expect(await prefs.username, isNull);
      expect(await prefs.sessionCookie(username: 'alice'), isNull);
      expect(adapter.requests, hasLength(1));
    });

    test('browsing while signed out cannot cancel a web login', () async {
      await repository.logout();
      final Future<String?> login = repository.loginWithCookie(
        'user=alice&new',
      );
      expect(await repository.savedSessionCookie(), isNull);
      expect(await login, 'alice');
      expect(await repository.savedSessionCookie(), 'user=alice&new');
      expect(adapter.requests.single.uri.path, '/news');
    });

    test('a CAPTCHA on the item prompts for login without voting', () async {
      saved = (username: 'alice', cookie: 'user=alice&session');
      adapter.itemPages.add('<form><input name="captcha"></form>');
      final Future<String> prompt = repository.loginRequired.first;
      expect(await repository.upvote(id: 42, upvote: true), isFalse);
      expect(saved, isNull);
      expect(await prompt, 'alice');
      expect(adapter.requests.single.uri.path, '/item');
      verifyNever(() => preferenceRepository.password);
    });

    test(
      'saves only a verified session and reuses it across launches',
      () async {
        await repository.logout();
        expect(await repository.loginWithCookie('user=alice&fresh'), 'alice');
        expect(username, 'alice');
        expect(password, isNull);
        expect(await relaunch().sessionCookie(), 'user=alice&fresh');
        final _Request request = adapter.requests.single;
        expect(request.uri.toString(), 'https://news.ycombinator.com/news');
        expect(request.options.followRedirects, isFalse);
        expect(
          request.options.headers[HttpHeaders.cookieHeader],
          'user=alice&fresh',
        );
        expect(request.body, isEmpty);
      },
    );

    test('rejects malformed or multiple cookies before sending them', () async {
      for (final String cookie in <String>[
        'user=',
        'other=x',
        'user=x; a=b',
        'user=x\r\nheader: value',
      ]) {
        expect(await repository.loginWithCookie(cookie), isNull);
      }
      expect(adapter.requests, isEmpty);
      expect(saved, isNull);
    });

    test('rejects another account, a logged-out page or a challenge', () async {
      expect(
        await repository.loginWithCookie(
          'user=alice&fresh',
          expectedUser: 'bob',
        ),
        isNull,
      );
      adapter.news = '<span class="pagetop"><a href="login">login</a></span>';
      expect(await repository.loginWithCookie('user=expired'), isNull);
      adapter.news = 'CAPTCHA';
      expect(await repository.loginWithCookie('user=bad'), isNull);
      expect(saved, isNull);
    });

    test(
      'a redirect without a user cookie is not a successful login',
      () async {
        adapter.cookies.clear();
        expect(
          await repository.login(username: 'bob', password: 'pw'),
          isFalse,
        );
        expect(username, 'alice');
      },
    );

    test('reading a discarded session never triggers login', () async {
      expect(await repository.savedSessionCookie(), isNull);
      saved = (username: 'alice', cookie: 'user=alice&old');
      expect(await repository.savedSessionCookie(), saved!.cookie);
      await repository.invalidateSession(saved!.cookie, prompt: false);
      expect(await repository.savedSessionCookie(), isNull);
      expect(adapter.requests, isEmpty);
      verifyNever(() => preferenceRepository.password);
    });

    test(
      'an expired passwordless session prompts without a login POST',
      () async {
        password = null;
        final Future<String> prompt = repository.loginRequired.first;
        expect(await repository.upvote(id: 42, upvote: true), isFalse);
        expect(await prompt, 'alice');
        expect(adapter.requests, isEmpty);
      },
    );
  });

  group('flag', () {
    const String host = 'https://news.ycombinator.com';
    const String flag =
        '<a href="flag?id=42&amp;auth=token&amp;goto=item%3Fid%3D42">flag</a>';
    const String unflag =
        '<a href="flag?id=42&amp;un=t&amp;auth=token">unflag</a>';
    const String other =
        '<a href="flag?id=420&amp;auth=other&amp;un=t">unflag</a>';

    setUp(() {
      saved = (username: 'alice', cookie: 'user=alice&session');
    });

    test('uses the token for this item and checks the result', () async {
      adapter.itemPages.addAll(<String>['$other$flag', unflag]);

      expect(await repository.flag(id: 42), isTrue);
      expect(
        adapter.requests.map((_Request request) => request.uri.toString()),
        <String>[
          '$host/item?id=42',
          '$host/flag?id=42&auth=token&goto=item%3Fid%3D42',
          '$host/item?id=42',
        ],
      );
      for (final _Request request in adapter.requests) {
        expect(request.options.method, 'GET');
        expect(request.options.followRedirects, isFalse);
        expect(
          request.options.headers[HttpHeaders.cookieHeader],
          saved!.cookie,
        );
        expect(request.body, isEmpty);
      }
    });

    test('does not undo a flag on a repeated request', () async {
      adapter.itemPages.add(unflag);

      expect(await repository.flag(id: 42), isTrue);
      expect(adapter.requests.single.uri.path, '/item');
    });

    test('unflags the item and checks for its flag link', () async {
      adapter.itemPages.addAll(<String>['$other$unflag', '$other$flag']);

      expect(await repository.flag(id: 42, unflag: true), isTrue);
      expect(
        adapter.requests.map((_Request request) => request.uri.toString()),
        <String>[
          '$host/item?id=42',
          '$host/flag?id=42&auth=token&un=t&goto=item%3Fid%3D42',
          '$host/item?id=42',
        ],
      );
    });

    test('does not reflag an item already unflagged on Hacker News', () async {
      adapter.itemPages.add(flag);

      expect(await repository.flag(id: 42, unflag: true), isTrue);
      expect(adapter.requests.single.uri.path, '/item');
    });

    test('requires a flag link for this item to confirm removal', () async {
      for (final String page in <String>[unflag, other]) {
        adapter.itemPages.addAll(<String>[unflag, page]);

        expect(await repository.flag(id: 42, unflag: true), isFalse);
      }
    });

    test('a redirect without an unflag link is not confirmation', () async {
      adapter.itemPages.addAll(<String>[flag, '$other$flag']);

      expect(await repository.flag(id: 42), isFalse);
      expect(adapter.requests, hasLength(3));
    });

    test('requires a token for this item on Hacker News', () async {
      adapter.itemPages.add(
        '$other<a href="flag?id=42">flag</a> '
        '<a href="https://example.com/flag?id=42&amp;auth=x">flag</a>',
      );

      expect(await repository.flag(id: 42), isFalse);
      expect(adapter.requests.single.uri.path, '/item');
    });

    test('a rejected web session requires an interactive login', () async {
      password = null;
      adapter.itemPages.add(
        '<span class="pagetop"><a href="login?goto=news">login</a></span>',
      );
      final Future<String> prompt = repository.loginRequired.first;
      expect(await repository.flag(id: 42), isFalse);
      expect(await prompt, 'alice');
      expect(saved, isNull);
      expect(adapter.requests.single.uri.path, '/item');
    });

    test('reports a refused flag request', () async {
      adapter.itemPages.add(flag);
      adapter.statusCode = HttpStatus.forbidden;

      expect(await repository.flag(id: 42), isFalse);
      expect(adapter.requests, hasLength(2));
    });
  });

  group('item actions', () {
    setUp(() {
      password = null;
      saved = (username: 'alice', cookie: 'user=alice&session');
    });

    test('votes with the exact item and direction, never a password', () async {
      for (final String how in <String>['up', 'down', 'un']) {
        adapter.itemPages.add(
          '<a href="vote?id=40&amp;how=$how&amp;auth=other">other</a> '
          '<a href="vote?id=42&amp;how=ignore&amp;auth=wrong">wrong</a> '
          '<a href="vote?id=42&amp;how=$how&amp;auth=token">vote</a>',
        );
        final bool success = how == 'down'
            ? await repository.downvote(id: 42, downvote: true)
            : await repository.upvote(id: 42, upvote: how == 'up');
        expect(success, isTrue);
        final Uri action = adapter.requests.last.uri;
        expect(action.path, '/vote');
        expect(action.queryParameters, <String, String>{
          'id': '42',
          'auth': 'token',
          'how': how,
          'goto': 'item?id=42',
        });
      }
      expect(adapter.requests, hasLength(6));
      for (final _Request request in adapter.requests) {
        expect(request.options.method, 'GET');
        expect(request.options.followRedirects, isFalse);
        expect(request.uri.origin, 'https://news.ycombinator.com');
        expect(
          request.options.headers[HttpHeaders.cookieHeader],
          saved!.cookie,
        );
        expect(request.body, isEmpty);
      }
      verifyNever(() => preferenceRepository.password);
    });

    test('uses item-specific favorite links', () async {
      adapter.itemPages.addAll(<String>[
        '<a href="/fave?id=42&amp;auth=f">favorite</a>',
        '<a href="/fave?id=42&amp;auth=f&amp;un=t">unfavorite</a>',
      ]);
      expect(await repository.favorite(id: 42, favorite: true), isTrue);
      expect(
        adapter.requests.last.uri.queryParameters.containsKey('un'),
        isFalse,
      );
      expect(await repository.favorite(id: 42, favorite: false), isTrue);
      expect(adapter.requests.last.uri.queryParameters['un'], 't');
    });

    test('vouches with the up token for the requested item only', () async {
      adapter.itemPages.add('''
        <a href="vouch?id=43&amp;how=up&amp;auth=reply">vouch</a>
        <a href="vouch?id=42&amp;how=un&amp;auth=undo">unvouch</a>
        <a href="/vouch?id=42&amp;how=up&amp;auth=v">vouch</a>
      ''');
      expect(await repository.vouch(id: 42), isTrue);
      expect(adapter.requests, hasLength(2));
      final Uri action = adapter.requests.last.uri;
      expect(action.path, '/vouch');
      expect(action.queryParameters, <String, String>{
        'id': '42',
        'how': 'up',
        'auth': 'v',
        'goto': 'item?id=42',
      });
    });

    test('a plain vouch link still sends how=up', () async {
      adapter.itemPages.add('<a href="/vouch?id=42&amp;auth=v">vouch</a>');
      expect(await repository.vouch(id: 42), isTrue);
      expect(adapter.requests.last.uri.queryParameters['how'], 'up');
    });

    test('uses only the undo token for the requested item', () async {
      adapter.itemPages.add('''
        <a href="vouch?id=43&amp;how=un&amp;auth=reply">unvouch</a>
        <a href="/vouch?id=42&amp;how=up&amp;auth=up">vouch</a>
        <a href="vouch?id=42&amp;how=un&amp;auth=undo">unvouch</a>
      ''');
      expect(await repository.vouch(id: 42, unvouch: true), isTrue);
      expect(adapter.requests, hasLength(2));
      final _Request request = adapter.requests.last;
      expect(request.uri.path, '/vouch');
      expect(request.uri.queryParameters, <String, String>{
        'id': '42',
        'how': 'un',
        'auth': 'undo',
        'goto': 'item?id=42',
      });
      expect(request.options.headers[HttpHeaders.cookieHeader], saved!.cookie);
      expect(request.options.followRedirects, isFalse);
      verifyNever(() => preferenceRepository.password);
    });

    test('uses the explicit direction when the link has no text', () async {
      for (final String how in <String>['up', 'un']) {
        adapter.itemPages.add(
          '<a href="/vouch?id=42&amp;auth=v&amp;how=$how"></a>',
        );
        expect(await repository.vouch(id: 42, unvouch: how == 'un'), isTrue);
        expect(adapter.requests.last.uri.queryParameters['how'], how);
      }
    });

    test('preserves an explicit un=t from an unvouch link', () async {
      adapter.itemPages.add(
        '<a href="/vouch?id=42&amp;auth=x&amp;un=t">unvouch</a>',
      );
      expect(await repository.vouch(id: 42, unvouch: true), isTrue);
      expect(adapter.requests.last.uri.queryParameters, <String, String>{
        'id': '42',
        'auth': 'x',
        'un': 't',
        'goto': 'item?id=42',
      });
    });

    test('repeating either action never sends the opposite token', () async {
      adapter.itemPages.addAll(<String>[
        '<a href="vouch?id=42&amp;how=un&amp;auth=v">unvouch</a>',
        '<a href="/vouch?id=42&amp;auth=v">unvouch</a>',
        '<a href="/vouch?id=42&amp;how=up&amp;auth=v">vouch</a>',
      ]);
      expect(await repository.vouch(id: 42), isTrue);
      expect(await repository.vouch(id: 42), isTrue);
      expect(await repository.vouch(id: 42, unvouch: true), isTrue);
      expect(adapter.requests.map((_Request r) => r.uri.path), <String>[
        '/item',
        '/item',
        '/item',
      ]);
    });

    test('ignores unrelated or ambiguous vouch links', () async {
      for (final String link in <String>[
        '<a href="vouch?id=42&amp;how=un&amp;auth=v">vouch</a>',
        '<a href="vouch?id=42&amp;un=t&amp;auth=v">vouch</a>',
        '<a href="vouch?id=42&amp;how=up&amp;auth=v">unvouch</a>',
        '<a href="vouch?id=43&amp;how=un&amp;auth=v">unvouch</a>',
        '<a href="vouch?id=42&amp;how=un">unvouch</a>',
        '<a href="vouch?id=42&amp;id=12&amp;auth=v">unvouch</a>',
        '<a href="vouch?id=42&amp;auth=x&amp;auth=y">unvouch</a>',
        '<a href="vouch?id=42&amp;auth=%FF">unvouch</a>',
        '''
        <div class="commtext">
          <a href="vouch?id=42&amp;auth=x">unvouch</a>
        </div>
        ''',
        '<a href="https://example.org/vouch?id=42&amp;auth=x">unvouch</a>',
        '<a href="vouch?id=42&amp;how=down&amp;auth=v">vouch</a>',
        '<a href="vouch?id=42&amp;how=un&amp;how=up&amp;auth=v">vouch</a>',
      ]) {
        adapter.itemPages.add(link);
        expect(await repository.vouch(id: 42), isFalse, reason: link);
        adapter.itemPages.add(link);
        expect(
          await repository.vouch(id: 42, unvouch: true),
          isFalse,
          reason: link,
        );
      }
      expect(
        adapter.requests.map((_Request r) => r.uri.path),
        everyElement('/item'),
      );
    });

    test('a login redirect never replays an unvouch', () async {
      adapter
        ..itemPages.add(
          '<a href="/vouch?id=42&amp;how=un&amp;auth=u">unvouch</a>',
        )
        ..location = '/login';
      final Future<String> prompt = repository.loginRequired.first;
      expect(await repository.vouch(id: 42, unvouch: true), isFalse);
      expect(await prompt, 'alice');
      expect(adapter.requests, hasLength(2));
    });

    test('does not mistake a challenge or login redirect for a vote', () async {
      const String link = '<a href="vote?id=42&amp;how=up&amp;auth=x">up</a>';
      adapter.itemPages.addAll(<String>[link, link]);
      adapter.statusCode = HttpStatus.ok;
      expect(await repository.upvote(id: 42, upvote: true), isFalse);
      adapter
        ..statusCode = HttpStatus.found
        ..location = '/login?goto=news';
      final Future<String> prompt = repository.loginRequired.first;
      expect(await repository.upvote(id: 42, upvote: true), isFalse);
      expect(await prompt, 'alice');
      expect(saved, isNull);
      expect(adapter.requests, hasLength(4));
    });

    test('does nothing when no one is logged in', () async {
      username = null;
      expect(await repository.vouch(id: 42), isFalse);
      expect(adapter.requests, isEmpty);
    });
  });
}
