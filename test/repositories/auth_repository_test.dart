import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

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
  List<String> cookies = <String>[
    'user=alice&0123abcd; Expires=Wed, 15 Dec 2027 00:00:00 GMT; HttpOnly',
  ];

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
    if (options.uri.path == '/item') {
      return ResponseBody.fromString(itemPages.removeAt(0), HttpStatus.ok);
    }
    return ResponseBody.fromString(
      '',
      statusCode,
      headers: <String, List<String>>{
        if (statusCode == HttpStatus.found) ...<String, List<String>>{
          HttpHeaders.locationHeader: <String>['news'],
          HttpHeaders.setCookieHeader: cookies,
        },
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MockPreferenceRepository preferenceRepository;
  late _HackerNewsAdapter adapter;
  late Dio dio;
  late AuthRepository repository;
  String? username;
  String? password;

  /// What the device keeps between launches.
  ({String username, String cookie})? saved;

  /// The app after a restart: nothing in memory, the same device storage.
  AuthRepository relaunch({RemoteConfigState Function()? remoteConfig}) =>
      AuthRepository(
        dio: dio,
        preferenceRepository: preferenceRepository,
        remoteConfig: remoteConfig,
      );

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
        password: any(named: 'password'),
      ),
    ).thenAnswer((Invocation invocation) async {
      username = invocation.namedArguments[#username] as String;
      password = invocation.namedArguments[#password] as String;
    });
    adapter = _HackerNewsAdapter();
    dio = Dio()..httpClientAdapter = adapter;
    repository = relaunch();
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

    test('sends the password once for all the threads opened', () async {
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

    test('logging in or out removes the saved session', () async {
      await repository.sessionCookie();
      expect(saved, isNotNull);

      await repository.logout();
      expect(saved, isNull);

      saved = (username: 'bob', cookie: 'user=bob&stale');
      expect(
        await repository.login(username: 'bob', password: 'correct horse'),
        isTrue,
      );
      expect(saved, isNull);
    });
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

    test('checks only HN flag links within the configured actions', () async {
      repository = relaunch(
        remoteConfig: () => const RemoteConfigState(
          data: <String, dynamic>{'flagLinkSelector': '.actions a'},
        ),
      );
      adapter.itemPages.add('''
        $flag
        <div class="actions">
          <a>missing href</a>
          <a href="https://example.com/flag?id=42&amp;auth=x">flag</a>
          <a href="vote?id=42&amp;auth=x">vote</a>
          $unflag
        </div>
      ''');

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

    test('invalidates a session that Hacker News rejected', () async {
      adapter.itemPages.add(
        '<span class="pagetop"><a href="login?goto=news">login</a></span>',
      );

      expect(await repository.flag(id: 42), isFalse);
      expect(saved, isNull);
      expect(adapter.requests.single.uri.path, '/item');
    });

    test(
      'detects an expired session using the current login selector',
      () async {
        RemoteConfigState config = const RemoteConfigState.init();
        repository = relaunch(remoteConfig: () => config);
        config = const RemoteConfigState(
          data: <String, dynamic>{'loginLinkSelector': 'a.sign-in'},
        );
        adapter.itemPages.add('<a class="sign-in">login</a>$unflag');

        expect(await repository.flag(id: 42), isFalse);
        expect(saved, isNull);
        expect(adapter.requests.single.uri.path, '/item');
      },
    );

    test('reports a refused flag request', () async {
      adapter.itemPages.add(flag);
      adapter.statusCode = HttpStatus.forbidden;

      expect(await repository.flag(id: 42), isFalse);
      expect(adapter.requests, hasLength(2));
    });
  });

  group('vouch', () {
    test('posts a vouch for the item straight to Hacker News', () async {
      expect(await repository.vouch(id: 42), isTrue);
      expect(adapter.requests.single.uri.path, '/vouch');
      expect(adapter.requests.single.uri.host, 'news.ycombinator.com');
      expect(adapter.requests.single.body, <String, String>{
        'acct': 'alice',
        'pw': 'hunter2',
        'id': '42',
        'how': 'up',
      });
    });

    test('reports a vouch Hacker News did not accept', () async {
      adapter.statusCode = HttpStatus.ok;

      expect(await repository.vouch(id: 42), isFalse);
    });

    test('does nothing when no one is logged in', () async {
      username = null;
      password = null;

      expect(await repository.vouch(id: 42), isFalse);
      expect(adapter.requests, isEmpty);
    });
  });
}
