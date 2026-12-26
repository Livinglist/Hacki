import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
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
      when(
        () => remoteConfigCubit.state,
      ).thenReturn(const RemoteConfigState.init());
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
      verifyNoMoreInteractions(hackerNewsRepository);
    });

    // Consume the entire stream, advancing the test clock through the
    // rate-limit delay so each page can commit its More link.
    Future<List<Story>> readPage(
      WidgetTester tester,
      StoryType type,
      int page,
    ) async {
      final Future<List<Story>> stories = repository
          .fetchStoriesStream(type, page: page)
          .toList();
      await tester.pump();
      await tester.pump(AppDurations.twoSeconds);
      return stories;
    }

    testWidgets(
      'keeps the pool and hiring cursors separate across offline downloads',
      (WidgetTester tester) async {
        final String rows = _storyRows(id: 1, authorHtml: _classlessAuthor);
        responseHtml = _page("$rows${_moreLink('pool?next=321&amp;n=31')}");
        await readPage(tester, StoryType.pool, 1);
        responseHtml = _page(
          "${rows.replaceFirst('https://example.com/story/1', 'item?id=1')}"
          "${_moreLink('submitted?id=whoishiring&amp;next=42&amp;n=31')}",
        );
        final Story hiring = (await readPage(
          tester,
          StoryType.whoIsHiring,
          1,
        )).single;
        expect(hiring.url, 'https://news.ycombinator.com/item?id=1');

        responseHtml = _page(rows);
        final Future<List<int>> ids = repository.fetchStoryIds(StoryType.pool);
        await tester.pump(Duration.zero);
        expect(await ids, <int>[1]);
        await readPage(tester, StoryType.pool, 2);
        await readPage(tester, StoryType.whoIsHiring, 2);
        expect(await readPage(tester, StoryType.pool, 3), isEmpty);
        expect(requests.map((Uri uri) => uri.toString()), <String>[
          'https://news.ycombinator.com/pool',
          'https://news.ycombinator.com/submitted?id=whoishiring',
          'https://news.ycombinator.com/pool',
          'https://news.ycombinator.com/pool?next=321&n=31',
          'https://news.ycombinator.com/submitted?id=whoishiring&next=42&n=31',
        ]);
      },
    );

    testWidgets('preserves the front page date while paging', (
      WidgetTester tester,
    ) async {
      responseHtml = _page(
        '${_storyRows(id: 1, authorHtml: _classlessAuthor)}'
        "${_moreLink('front?day=2026-12-20&amp;p=2')}",
      );
      await readPage(tester, StoryType.front, 1);
      await readPage(tester, StoryType.front, 2);
      expect(requests.last.query, 'day=2026-12-20&p=2');
    });

    for (final bool hasMore in <bool>[true, false]) {
      testWidgets(
        'retries a timed-out page ${hasMore ? 'with' : 'without'} a More link',
        (WidgetTester tester) async {
          const StoryType type = StoryType.ask;
          responseHtml = _page(_moreLink('ask?next=41&amp;n=31'));
          await readPage(tester, type, 1);

          // Fail the full-text request after the first story has been emitted.
          final String question = _storyRows(
            id: 42,
            authorHtml: _classlessAuthor,
          ).replaceFirst('Story 42', 'Ask HN: Example?');
          responseHtml = _page(
            '${_storyRows(id: 41, authorHtml: _classlessAuthor)}'
            '$question'
            '${_storyRows(id: 43, authorHtml: _classlessAuthor)}'
            "${hasMore ? _moreLink('ask?next=71&amp;n=61') : ''}",
          );
          when(
            () => hackerNewsRepository.fetchStory(id: 42),
          ).thenAnswer((_) => Completer<Story?>().future);
          final Future<void> failure = expectLater(
            repository.fetchStoriesStream(type, page: 2).toList(),
            throwsA(isA<TimeoutException>()),
          );
          await tester.pump();
          await tester.pump(AppDurations.fiveSeconds);
          await failure;
          expect(repository.hasNextPage(type), isTrue);

          when(
            () => hackerNewsRepository.fetchStory(id: 42),
          ).thenAnswer((_) async => null);
          final List<Story> retry = await readPage(tester, type, 2);
          expect(retry.map((Story story) => story.id), <int>[41, 42, 43]);
          verify(() => hackerNewsRepository.fetchStory(id: 42)).called(2);
          expect(repository.hasNextPage(type), hasMore);

          responseHtml = _page('');
          await readPage(tester, type, 3);
          expect(requests.map((Uri url) => url.toString()), <String>[
            'https://news.ycombinator.com/ask',
            'https://news.ycombinator.com/ask?next=41&n=31',
            'https://news.ycombinator.com/ask?next=41&n=31',
            if (hasMore) 'https://news.ycombinator.com/ask?next=71&n=61',
          ]);
        },
      );
    }

    test('reads highlights directly from flat comment rows', () async {
      responseHtml = _page('''
<tr class="athing" id="42"><td class="default">
  <span class="comhead"><a href="user?id=alice">alice</a>
    <span class="age" title="2026-11-13T17:55:28"></span>
    <span class="navs"><a href="item?id=11">parent</a></span>
  </span>
  <div class="commtext c00">First
line<p>See <a href="https://example.com/full">example…</a></p></div>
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
      expect(
        comments.single.text,
        'First line\n\nSee https://example.com/full',
      );
      await repository.fetchListComments(StoryType.highlights, page: 2);
      expect(requests.last.query, 'next=21');
    });

    test('uses configured highlight rows, metadata and More links', () async {
      when(() => remoteConfigCubit.state).thenReturn(
        const RemoteConfigState(
          data: <String, dynamic>{
            'listCommentSelector': '.highlight',
            'listCommentTextSelector': '.body',
            'listCommentParentSelector': '.parent',
            'listCommentAgeSelector': 'time',
            'listCommentAuthorSelector': '.author',
            'moreLinkPrimarySelector': '.forward',
            'moreLinkSelector': '.older',
          },
        ),
      );
      responseHtml = _page('''
<tr class="highlight" id="42"><td>
  <span class="author">alice</span>
  <time title="2026-11-13T17:55:28"></time>
  <a class="parent" href="item?id=11">parent</a>
  <div class="body">Hello</div>
</td></tr>
<tr><td>
  <a class="morelink" href="highlights?next=1">Other</a>
  <a class="forward" href="highlights?next=2">Next</a>
</td></tr>
''');
      const StoryType type = StoryType.highlights;
      final List<Comment> comments = await repository.fetchListComments(
        type,
        page: 1,
      );
      expect(comments.single.id, 42);
      expect(comments.single.by, 'alice');
      expect(comments.single.parent, 11);
      expect(comments.single.time, isPositive);
      expect(comments.single.text, 'Hello');

      responseHtml = _page('''
<tr><td><a class="older" href="highlights?next=3">Older</a></td></tr>
''');
      await repository.fetchListComments(type, page: 2);
      expect(requests.last.query, 'next=2');
      await repository.fetchListComments(type, page: 3);
      expect(requests.last.query, 'next=3');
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

    test('uses configured fallback selectors for story metadata', () async {
      when(() => remoteConfigCubit.state).thenReturn(
        const RemoteConfigState(
          data: <String, dynamic>{
            'userFallbackSelector': '.author',
            'ageFallbackSelector': '.timestamp',
          },
        ),
      );
      responseHtml = _page(
        _storyRows(
          id: 1,
          authorHtml: '<span class="author">alice</span>',
        ).replaceFirst('class="age"', 'class="timestamp"'),
      );

      final Story story = await repository
          .fetchStoriesStream(StoryType.pool, page: 1)
          .first;

      expect(story.by, 'alice');
      expect(story.time, isPositive);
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

  group('fetchCommentsStream and fetchFavorites', () {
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
      when(
        () => remoteConfigCubit.state,
      ).thenReturn(const RemoteConfigState.init());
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

    testWidgets('selects configured favorite rows', (
      WidgetTester tester,
    ) async {
      when(() => remoteConfigCubit.state).thenReturn(
        const RemoteConfigState(
          data: <String, dynamic>{'favoriteSelector': '.starred'},
        ),
      );
      pages[1] = _page('<tr id="42" class="starred"><td>Story</td></tr>');
      final Future<Iterable<int>> ids = repository.fetchFavorites(of: 'alice');
      await tester.pump(Duration.zero);

      // Only the first story page has a result. The next story page and
      // the first comment page each incur another rate-limit delay.
      pages.clear();
      await tester.pump(AppDurations.twoSeconds * 3);

      expect(await ids, <int>[42]);
    });

    test('uses configured login links and dead comment headers', () async {
      when(() => remoteConfigCubit.state).thenReturn(
        const RemoteConfigState(
          data: <String, dynamic>{
            'loginLinkSelector': '.sign-in',
            'commentHeaderSelector': '.status',
            'deadMarker': '[removed]',
          },
        ),
      );
      final String row = _commentRow(id: 2, author: 'alice', text: 'Hello');
      pages[1] = _page(
        row.replaceFirst('<br>', '<span class="status">[removed]</span>'),
        topBar: '<a class="sign-in">Login</a>',
      );
      int expired = 0;

      final Comment comment = await repository
          .fetchCommentsStream(
            story(descendants: 1),
            cookie: 'user=session',
            onSessionExpired: () => expired++,
          )
          .first;

      expect(expired, 1);
      expect(comment.dead, isTrue);
    });

    test(
      'checks the author parent when the header no longer matches',
      () async {
        pages[1] = _page(
          _commentRow(
            id: 2,
            author: 'alice',
            text: 'Hello',
            marks: '[dead]',
          ).replaceFirst('comhead', 'new-header'),
        );

        final Comment comment = await repository
            .fetchCommentsStream(story(descendants: 1), cookie: 'user=session')
            .first;

        expect(comment.dead, isTrue);
      },
    );

    test('joins wrapped prose and preserves paragraphs and code', () async {
      pages[1] = _page(
        _commentRow(
          id: 51046169,
          author: 'alice',
          text:
              'I think\nit depends on your usage.\n'
              '<p>Some \r\n  <i>text</i> &amp; code.\n'
              '<p><pre><code>first\n  [break]\nlast</code></pre>',
        ),
      );

      final Comment comment = await repository
          .fetchCommentsStream(story(descendants: 1))
          .single;

      expect(
        comment.text,
        'I think it depends on your usage.\n\nSome *text* & code.'
        '\n\n<pre><code>first\n  [break]\nlast</code></pre>',
      );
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
      final String selector = const RemoteConfigState.init().userSelector;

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
