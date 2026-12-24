import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:html/parser.dart';
import 'package:mocktail/mocktail.dart';

import '../mocks/mocks.dart';

class _MockRemoteConfigCubit extends Mock implements RemoteConfigCubit {}

void main() {
  group('Hacker News lists', () {
    late _MockRemoteConfigCubit remoteConfigCubit;
    late MockHackerNewsRepository hackerNewsRepository;
    late HttpClient httpClient;
    late Dio dio;
    late Dio commentsDio;
    late HackerNewsWebRepository repository;
    late String responseHtml;
    late List<Uri> requests;

    setUp(() {
      requests = <Uri>[];
      remoteConfigCubit = _MockRemoteConfigCubit();
      when(() => remoteConfigCubit.state).thenReturn(RemoteConfigState.init());
      hackerNewsRepository = MockHackerNewsRepository();
      httpClient = HttpClient();
      dio = Dio();
      commentsDio = Dio();
      repository = HackerNewsWebRepository(
        remoteConfigCubit: remoteConfigCubit,
        hackerNewsRepository: hackerNewsRepository,
        httpClient: httpClient,
        dio: dio,
        dioWithCache: commentsDio,
      );
      dio.interceptors
        ..clear()
        ..add(
          InterceptorsWrapper(
            onRequest:
                (RequestOptions options, RequestInterceptorHandler handler) {
                  requests.add(options.uri);
                  handler.resolve(
                    Response<String>(
                      requestOptions: options,
                      statusCode: HttpStatus.ok,
                      data: responseHtml,
                    ),
                  );
                },
          ),
        );
    });

    tearDown(() {
      dio.close(force: true);
      commentsDio.close(force: true);
      httpClient.close(force: true);
      verifyNever(() => hackerNewsRepository.fetchStory(id: any(named: 'id')));
    });

    test(
      'keeps the pool and hiring cursors separate across offline downloads',
      () async {
        final String rows = _storyRows(id: 1, authorHtml: _classlessAuthor);
        responseHtml = _page("$rows${_moreLink('pool?next=321&amp;n=31')}");
        await repository.fetchStoriesStream(StoryType.pool, page: 1).first;
        responseHtml = _page(
          "${rows.replaceFirst('https://example.com/story/1', 'item?id=1')}"
          "${_moreLink('submitted?id=whoishiring&amp;next=42&amp;n=31')}",
        );
        final Story hiring = await repository
            .fetchStoriesStream(StoryType.whoIsHiring, page: 1)
            .first;
        expect(hiring.url, 'https://news.ycombinator.com/item?id=1');

        responseHtml = _page(rows);
        expect(await repository.fetchStoryIds(StoryType.pool), <int>[1]);
        await repository.fetchStoriesStream(StoryType.pool, page: 2).first;
        await repository
            .fetchStoriesStream(StoryType.whoIsHiring, page: 2)
            .first;
        expect(
          await repository.fetchStoriesStream(StoryType.pool, page: 3).isEmpty,
          isTrue,
        );
        expect(requests.map((Uri uri) => uri.toString()), <String>[
          'https://news.ycombinator.com/pool',
          'https://news.ycombinator.com/submitted?id=whoishiring',
          'https://news.ycombinator.com/pool',
          'https://news.ycombinator.com/pool?next=321&n=31',
          'https://news.ycombinator.com/submitted?id=whoishiring&next=42&n=31',
        ]);
      },
    );

    test('preserves the front page date while paging', () async {
      responseHtml = _page(
        '${_storyRows(id: 1, authorHtml: _classlessAuthor)}'
        "${_moreLink('front?day=2026-12-20&amp;p=2')}",
      );
      await repository.fetchStoriesStream(StoryType.front, page: 1).first;
      await repository.fetchStoriesStream(StoryType.front, page: 2).first;
      expect(requests.last.query, 'day=2026-12-20&p=2');
    });

    test('reads highlights directly from flat comment rows', () async {
      responseHtml = _page('''
<tr class="athing" id="42"><td class="default">
  <span class="comhead"><a href="user?id=alice">alice</a>
    <span class="age" title="2026-11-13T17:55:28"></span>
    <span class="navs"><a href="item?id=11">parent</a></span>
  </span>
  <div class="commtext c00">First<p>Second</p></div>
</td></tr>
<tr><td><a class="morelink" href="highlights?next=21">More</a></td></tr>
''');
      final List<Comment> comments = await repository.fetchListComments(
        StoryType.highlights,
        page: 1,
      );
      expect(comments.single.id, 42);
      expect(comments.single.by, 'alice');
      expect(comments.single.parent, 11);
      expect(comments.single.text, 'First\n\nSecond');
      await repository.fetchListComments(StoryType.highlights, page: 2);
      expect(requests.last.query, 'next=21');
    });

    test('reads ranked users and only valid color swatches', () async {
      responseHtml = _page(
        '<tr class="athing"><td>1.</td><td><a href="user?id=alice">alice</a></td></tr>',
      );
      expect(await repository.fetchLeaders(), <String>['alice']);
      responseHtml = '''
<table><tr><td bgcolor="#111111"></td></tr>
<tr id="bigbox"><td><table><tr>
  <td bgcolor="#ff6600"></td><td bgcolor="red"></td>
</tr></table></td></tr></table>''';
      expect(await repository.fetchTopColors(), <String>['#ff6600']);
      expect(requests.map((Uri uri) => uri.path), <String>[
        '/leaders',
        '/topcolors',
      ]);
    });

    for (final bool hasLegacyClass in <bool>[false, true]) {
      test(
        'parses ${hasLegacyClass ? 'legacy' : 'classless'} author links',
        () async {
          responseHtml = _page(
            _storyRows(
              id: 1,
              authorHtml:
                  'by <a href="user?id=alice" '
                  '${hasLegacyClass ? 'class="hnuser"' : ''}>alice</a>',
            ),
          );

          final Story story = await repository
              .fetchStoriesStream(StoryType.top, page: 1)
              .first;

          expect(story.by, 'alice');
          expect(story.id, 1);
          expect(story.title, 'Story 1');
          expect(story.score, 42);
          expect(story.descendants, 7);
        },
      );
    }

    test('parses classless authors with a cached hnuser selector', () async {
      when(() => remoteConfigCubit.state).thenReturn(
        const RemoteConfigState(
          data: <String, dynamic>{'userSelector': '.subline > .hnuser'},
        ),
      );
      responseHtml = _page(
        _storyRows(id: 1, authorHtml: 'by <a href="user?id=alice">alice</a>'),
      );

      final Story story = await repository
          .fetchStoriesStream(StoryType.top, page: 1)
          .first;

      expect(story.by, 'alice');
    });

    test('preserves a matching configured author selector', () async {
      when(() => remoteConfigCubit.state).thenReturn(
        const RemoteConfigState(
          data: <String, dynamic>{'userSelector': '.custom-author'},
        ),
      );
      responseHtml = _page(
        _storyRows(
          id: 1,
          authorHtml: '''
by <a href="user?id=other">other</a>
<span class="custom-author">configured-user</span>''',
        ),
      );

      final Story story = await repository
          .fetchStoriesStream(StoryType.top, page: 1)
          .first;

      expect(story.by, 'configured-user');
    });

    test('reads all author text and trims surrounding whitespace', () async {
      responseHtml = _page(
        _storyRows(
          id: 1,
          authorHtml: '''
by <a href="user?id=alice">
  <span>ali</span>ce
</a>''',
        ),
      );

      final Story story = await repository
          .fetchStoriesStream(StoryType.top, page: 1)
          .first;

      expect(story.by, 'alice');
    });

    test('keeps authors aligned after an authorless story', () async {
      responseHtml = _page(
        '${_storyRows(id: 1, authorHtml: '')}'
        '${_storyRows(id: 2, authorHtml: 'by <a href="user?id=bob">bob</a>')}',
      );

      final List<Story> stories = await repository
          .fetchStoriesStream(StoryType.top, page: 1)
          .take(2)
          .toList();

      expect(stories.map((Story story) => story.id), <int>[1, 2]);
      expect(stories.map((Story story) => story.by), <String>['', 'bob']);
    });
  });

  group('fetchCommentsStream dead comments', () {
    const MethodChannel connectivityChannel = MethodChannel(
      'dev.fluttercommunity.plus/connectivity',
    );
    late _MockRemoteConfigCubit remoteConfigCubit;
    late HttpClient httpClient;
    late Dio dio;
    late Dio commentsDio;
    late HackerNewsWebRepository repository;
    late Map<int, String> pages;
    late List<RequestOptions> requests;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            connectivityChannel,
            (MethodCall call) async => <String>['wifi'],
          );
      remoteConfigCubit = _MockRemoteConfigCubit();
      when(() => remoteConfigCubit.state).thenReturn(RemoteConfigState.init());
      httpClient = HttpClient();
      dio = Dio();
      commentsDio = Dio();
      repository = HackerNewsWebRepository(
        remoteConfigCubit: remoteConfigCubit,
        hackerNewsRepository: MockHackerNewsRepository(),
        httpClient: httpClient,
        dio: dio,
        dioWithCache: commentsDio,
      );
      pages = <int, String>{};
      requests = <RequestOptions>[];
      for (final Dio client in <Dio>[dio, commentsDio]) {
        client.interceptors
          ..clear()
          ..add(
            InterceptorsWrapper(
              onRequest:
                  (RequestOptions options, RequestInterceptorHandler handler) {
                    requests.add(options);
                    final int page = int.parse(
                      options.uri.queryParameters['p']!,
                    );
                    handler.resolve(
                      Response<String>(
                        requestOptions: options,
                        statusCode: HttpStatus.ok,
                        data: pages[page] ?? _page(''),
                      ),
                    );
                  },
            ),
          );
      }
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(connectivityChannel, null);
      dio.close(force: true);
      commentsDio.close(force: true);
      httpClient.close(force: true);
    });

    Story story({required int descendants}) => Story.fromJson(<String, dynamic>{
      'id': 1,
      'descendants': descendants,
      'kids': const <int>[2],
    });

    test('marks dead comments and keeps what their author wrote', () async {
      final String alive = _commentRow(id: 2, author: 'alice', text: 'Alive');
      final String dead = _commentRow(
        id: 3,
        author: 'bob',
        text: 'Killed',
        indent: 1,
        marks: '[flagged] [dead]',
      );
      pages[1] = _page('$alive$dead');

      final List<Comment> comments = await repository
          .fetchCommentsStream(story(descendants: 1), cookie: 'user=session')
          .toList();

      expect(comments.map((Comment comment) => comment.id), <int>[2, 3]);
      expect(comments.first.dead, isFalse);
      expect(comments.first.isDeadWithText, isFalse);
      expect(comments.last.dead, isTrue);
      expect(comments.last.by, 'bob');
      expect(comments.last.text, 'Killed');
      expect(comments.last.parent, 2);
      expect(comments.last.isDeadWithText, isTrue);
    });

    test('sends the session only when one is given', () async {
      pages[1] = _page(_commentRow(id: 2, author: 'alice', text: 'Alive'));

      await repository
          .fetchCommentsStream(story(descendants: 1), cookie: 'user=session')
          .toList();
      await repository.fetchCommentsStream(story(descendants: 1)).toList();

      expect(requests, hasLength(2));
      expect(requests.first.headers[HttpHeaders.cookieHeader], 'user=session');
      expect(
        requests.last.headers.keys.map((String key) => key.toLowerCase()),
        isNot(contains(HttpHeaders.cookieHeader)),
      );
    });

    test(
      'dead comments do not count towards the comment total of the story',
      () async {
        final String dead = _commentRow(
          id: 2,
          author: 'bob',
          text: 'Killed',
          marks: '[dead]',
        );
        final String first = _commentRow(id: 3, author: 'alice', text: 'First');
        pages[1] = _page('$dead$first');
        pages[2] = _page(_commentRow(id: 4, author: 'carol', text: 'Second'));

        final List<Comment> comments = await repository
            .fetchCommentsStream(story(descendants: 2), cookie: 'user=session')
            .toList();

        expect(comments.map((Comment comment) => comment.id), <int>[2, 3, 4]);
        expect(requests, hasLength(2));
      },
    );

    test('reports a session that Hacker News no longer accepts', () async {
      final String row = _commentRow(id: 2, author: 'alice', text: 'Alive');
      pages[1] = _page(row, topBar: _loggedOutTopBar);
      pages[2] = _page(
        _commentRow(id: 3, author: 'carol', text: 'More'),
        topBar: _loggedOutTopBar,
      );
      int expired = 0;

      final List<Comment> comments = await repository
          .fetchCommentsStream(
            story(descendants: 2),
            cookie: 'user=session',
            onSessionExpired: () => expired++,
          )
          .toList();

      expect(comments.map((Comment comment) => comment.id), <int>[2, 3]);
      expect(expired, 1);
    });

    test(
      'an accepted session or an anonymous request reports nothing',
      () async {
        final String row = _commentRow(id: 2, author: 'alice', text: 'Alive');
        int expired = 0;

        pages[1] = _page(row, topBar: _loggedInTopBar);
        await repository
            .fetchCommentsStream(
              story(descendants: 1),
              cookie: 'user=session',
              onSessionExpired: () => expired++,
            )
            .toList();

        pages[1] = _page(row, topBar: _loggedOutTopBar);
        await repository
            .fetchCommentsStream(
              story(descendants: 1),
              onSessionExpired: () => expired++,
            )
            .toList();

        expect(expired, 0);
      },
    );

    test('a comment that quotes the marker is not dead', () async {
      pages[1] = _page(
        _commentRow(id: 2, author: 'alice', text: 'Why is this [dead]?'),
      );

      final Comment comment = await repository
          .fetchCommentsStream(story(descendants: 1))
          .single;

      expect(comment.dead, isFalse);
      expect(comment.text, 'Why is this [dead]?');
    });
  });

  group('author selector configuration', () {
    test('the default selector matches classless author links', () {
      final String selector = RemoteConfigState.init().userSelector;

      expect(
        parse(
          _page(_storyRows(id: 1, authorHtml: _classlessAuthor)),
        ).querySelector(selector)?.text,
        'alice',
      );
    });

    for (final String path in <String>[
      'assets/remote-config.json',
      'assets/remote-config-dev.json',
    ]) {
      test('$path matches classless author links', () {
        final Map<String, dynamic> config =
            jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
        final String selector = RemoteConfigState(data: config).userSelector;

        expect(
          parse(
            _page(_storyRows(id: 1, authorHtml: _classlessAuthor)),
          ).querySelector(selector)?.text,
          'alice',
        );
      });
    }
  });
}

const String _classlessAuthor = 'by <a href="user?id=alice">alice</a>';

/// The right side of the top bar as an anonymous visitor gets it.
const String _loggedOutTopBar =
    '<span class="pagetop"><a href="login?goto=item%3Fid%3D1">login</a></span>';

const String _loggedInTopBar = '''
<span class="pagetop"><a id="me" href="user?id=alice">alice</a> (1) |
<a id="logout" href="logout?auth=0&amp;goto=item%3Fid%3D1">logout</a></span>''';

String _page(String rows, {String topBar = ''}) =>
    '''
<table id="hnmain"><tbody><tr><td>$topBar</td></tr><tr><td><table><tbody>
$rows
</tbody></table></td></tr></tbody></table>''';

/// A comment the way Hacker News renders it in a thread. Dead comments carry
/// their [marks] in the head and are only rendered for users with showdead.
String _commentRow({
  required int id,
  required String author,
  required String text,
  int indent = 0,
  String marks = '',
}) =>
    '''
<tr class="athing comtr" id="$id"><td><table><tbody><tr>
  <td class="ind" indent="$indent"></td>
  <td class="default">
    <div><span class="comhead">
      <a href="user?id=$author" class="hnuser">$author</a>
      <span class="age" title="2026-11-13T17:55:28 1794592528">
        <a href="item?id=$id">3 hours ago</a>
      </span> $marks
      <span class="navs"><a href="#$id" class="clicky">parent</a></span>
    </span></div><br>
    <div class="comment"><div class="commtext c00">$text</div></div>
  </td>
</tr></tbody></table></td></tr>''';

String _moreLink(String href) =>
    '<tr><td><a class="morelink" href="$href">More</a></td></tr>';

String _storyRows({required int id, required String authorHtml}) =>
    '''
<tr class="athing" id="$id">
  <td class="title"><span class="titleline">
    <a href="https://example.com/story/$id">Story $id</a>
  </span></td>
</tr>
<tr><td class="subtext"><span class="subline">
  <span class="score" id="score_$id">42 points</span>
  $authorHtml
  <span class="age" title="2026-11-13T17:55:28">
    <a href="item?id=$id">3 hours ago</a>
  </span>
  | <a href="hide?id=$id">hide</a>
  | <a href="item?id=$id">7&nbsp;comments</a>
</span></td></tr>''';
