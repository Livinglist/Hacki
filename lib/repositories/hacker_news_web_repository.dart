import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_smart_retry/dio_smart_retry.dart';
import 'package:flutter/foundation.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/hacker_news_repository.dart';
import 'package:hacki/repositories/vouch_link.dart';
import 'package:hacki/utils/utils.dart';
import 'package:html/dom.dart' hide Comment;
import 'package:html/parser.dart';

/// Vouch states explicitly shown on a signed-in thread page, by item ID.
///
/// An unvouch link means the reader has already vouched (`true`). A vouch
/// link means they haven't (`false`). Omitted items keep their saved state.
typedef ThreadVouches = ({String username, Map<int, bool> vouched});

/// Hacker News lists, threads and favorites parsed from the website.
///
/// Each list tracks its own More link. Fetch pages in sequence, starting
/// at page one, and use [hasNextPage] to decide whether to request another.
class HackerNewsWebRepository with Loggable {
  HackerNewsWebRepository({
    RemoteConfigCubit? remoteConfigCubit,
    HackerNewsRepository? hackerNewsRepository,
    HttpClient? httpClient,
    Dio? dioWithCache,
    Dio? dio,
  }) : _httpClient = httpClient ?? HttpClient()
         ..idleTimeout = AppDurations.sec30
         ..maxConnectionsPerHost = 2,
       _dio = dio ?? Dio()
         ..interceptors.addAll(<Interceptor>[
           ..._interceptors,
           StoryCacheInterceptor(),
         ])
         ..options.headers[HttpHeaders.userAgentHeader] =
             Constants.iphoneUserAgent,
       _dioForComments = dioWithCache ?? Dio()
         ..interceptors.addAll(<Interceptor>[
           ..._interceptors,
           CacheInterceptor(),
         ])
         ..options.headers[HttpHeaders.userAgentHeader] =
             Constants.iphoneUserAgent,
       _remoteConfigCubit =
           remoteConfigCubit ?? locator.get<RemoteConfigCubit>(),
       _hackerNewsRepository =
           hackerNewsRepository ?? locator.get<HackerNewsRepository>() {
    _dio
      ..interceptors.add(
        RetryInterceptor(
          dio: _dio,
          retryEvaluator: (DioException error, int attempt) {
            final int? statusCode = error.response?.statusCode;
            if (statusCode == HttpStatus.tooManyRequests ||
                statusCode == HttpStatus.forbidden ||
                statusCode == HttpStatus.serviceUnavailable) {
              return false;
            }
            return RetryInterceptor.defaultRetryEvaluator(error, attempt);
          },
        ),
      )
      ..httpClientAdapter = HackerNewsFallbackAdapter(
        primary: IOHttpClientAdapter(createHttpClient: () => _httpClient),
      );
    _dioForComments.httpClientAdapter = HackerNewsFallbackAdapter(
      primary: IOHttpClientAdapter(createHttpClient: () => _httpClient),
    );
  }

  static List<Interceptor> get _interceptors => <Interceptor>[
    if (kDebugMode) LoggerInterceptor(),
    RefererInterceptor(),
  ];

  /// The client for fetching comments. We should be careful
  /// while fetching comments because it will easily trigger
  /// 503 from the server.
  final Dio _dioForComments;

  /// The client for fetching stories.
  final Dio _dio;

  final HttpClient _httpClient;

  final RemoteConfigCubit _remoteConfigCubit;
  final HackerNewsRepository _hackerNewsRepository;

  static const Map<String, String> _headers = <String, String>{
    HttpHeaders.userAgentHeader: Constants.iphoneUserAgent,
    HttpHeaders.acceptHeader:
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    HttpHeaders.acceptLanguageHeader: 'en-US,en;q=0.9',
    HttpHeaders.acceptEncodingHeader: 'gzip, deflate, br',
    HttpHeaders.connectionHeader: 'keep-alive',
  };

  static const String _storiesBaseUrl = 'https://news.ycombinator.com';

  String get _storySelector => _remoteConfigCubit.state.storySelector;

  String get _titlelineSelector => _remoteConfigCubit.state.titlelineSelector;

  String get _subtextSelector => _remoteConfigCubit.state.subtextSelector;

  String get _pointSelector => _remoteConfigCubit.state.pointSelector;

  String get _userSelector => _remoteConfigCubit.state.userSelector;

  String get _ageSelector => _remoteConfigCubit.state.ageSelector;

  String get _cmtCountSelector => _remoteConfigCubit.state.cmtCountSelector;

  String get _moreLinkSelector => _remoteConfigCubit.state.moreLinkSelector;

  final Map<StoryType, (int, Uri)> _nextPage = <StoryType, (int, Uri)>{};
  static const List<int> _rateLimitedStatusCode = <int>[
    HttpStatus.forbidden,
    HttpStatus.serviceUnavailable,
    HttpStatus.tooManyRequests,
  ];

  /// Whether the last successfully processed page for [type] had a More link.
  bool hasNextPage(StoryType type) => _nextPage.containsKey(type);

  Uri _listUrl(StoryType type) =>
      Uri.parse('$_storiesBaseUrl/${type.webPathParam}');

  Future<Document> _fetchDocument(Uri url) async {
    try {
      final Response<String> response = await _dio.getUri<String>(
        url,
        options: Options(headers: _headers, persistentConnection: true),
      );
      return parse(response.data ?? '');
    } on DioException catch (e) {
      logError('error fetching $url: $e');
      if (_rateLimitedStatusCode.contains(e.response?.statusCode)) {
        throw RateLimitedWithFallbackException(e.response?.statusCode);
      }
      rethrow;
    }
  }

  /// Starts a list at page one or follows its last More link.
  ///
  /// Page one always refreshes the list. Later pages must match the saved
  /// link, which remains valid for retries until processing succeeds.
  Future<Document?> _fetchListPage(StoryType type, int page) async {
    if (page == 1) return _fetchDocument(_listUrl(type));
    final (int, Uri)? next = _nextPage[type];
    if (next == null || next.$1 != page) return null;
    return _fetchDocument(next.$2);
  }

  /// Advances the list only after all rows have been processed.
  ///
  /// A full-text request can time out after the HTML arrives. Even on the
  /// last page, keep its URL until the caller has finished reading the page.
  void _completeListPage(StoryType type, int page, Document document) {
    final Element? more =
        document.querySelector('a.morelink') ??
        document.querySelector(_moreLinkSelector);
    final Uri? link = Uri.tryParse(more?.attributes['href'] ?? '');
    if (link != null && link.hasQuery) {
      // Keep the list endpoint fixed. HN supplies the full query, including
      // the date for Front or the user and next item ID for Who Is Hiring.
      _nextPage[type] = (page + 1, _listUrl(type).replace(query: link.query));
    } else {
      _nextPage.remove(type);
    }
  }

  /// Fetches first-page story IDs for an offline download.
  ///
  /// Bypasses the tab's More link so a download can run while the reader
  /// browses later pages of the same list.
  Future<List<int>> fetchStoryIds(StoryType type) async {
    final Document document = await _fetchDocument(_listUrl(type));
    return document
        .querySelectorAll(_storySelector)
        .map((Element row) => int.tryParse(row.id))
        .whereType<int>()
        .toList();
  }

  /// Fetches one page of comments from across multiple discussion threads.
  ///
  /// Each row appears at level zero. The parent link identifies its place
  /// in the original thread when present. Missing parent IDs use `-1`.
  Future<List<Comment>> fetchListComments(
    StoryType type, {
    required int page,
  }) async {
    final Document? document = await _fetchListPage(type, page);
    final List<Comment> comments = <Comment>[];
    if (document == null) return comments;
    for (final Element row in document.querySelectorAll('.athing')) {
      final int? id = int.tryParse(row.id);
      final Element? body = row.querySelector('.commtext');
      if (id == null || body == null) continue;
      final String? parentLink = row
          .querySelector('.navs > a[href^="item?id="]')
          ?.attributes['href'];
      final String? parentId = Uri.tryParse(
        parentLink ?? '',
      )?.queryParameters['id'];
      comments.add(
        Comment(
          id: id,
          parent: int.tryParse(parentId ?? '') ?? -1,
          time: _timestamp(row.querySelector('.age')) ?? 0,
          by:
              row.querySelector('.comhead a[href^="user?id="]')?.text.trim() ??
              '',
          text: HtmlUtils.parseHtml(body.innerHtml),
          score: 0,
          kids: const <int>[],
          dead: false,
          deleted: false,
          hidden: false,
          level: 0,
          isFromCache: false,
        ),
      );
    }
    _completeListPage(type, page, document);
    return comments;
  }

  static int? _timestamp(Element? age) {
    final String? date = age?.attributes['title']?.split(' ').first;
    return DateTime.tryParse(
      date ?? '',
    )?.copyWith(isUtc: true).millisecondsSinceEpoch;
  }

  /// Yields the distinct stories on one [page] in website order.
  ///
  /// Web-only lists yield the summaries available in the HTML. For lists
  /// with an API endpoint, a text post or incomplete row can trigger a
  /// separate request for the full story.
  Stream<Story> fetchStoriesStream(
    StoryType storyType, {
    required int page,
  }) async* {
    final Document? document = await _fetchListPage(storyType, page);
    if (document == null) return;
    final List<Element> titles = document.querySelectorAll(_storySelector);
    final List<Element> subtexts = document.querySelectorAll(_subtextSelector);
    final Set<int> fetchedStoryIds = <int>{};
    for (int i = 0; i < min(titles.length, subtexts.length); i++) {
      final Element titleElement = titles[i];
      final Element subtextElement = subtexts[i];

      final int? id = int.tryParse(titleElement.id);
      if (id == null || !fetchedStoryIds.add(id)) continue;

      // Fall back to the profile link if a cached selector still uses hnuser.
      final Element? userElement =
          subtextElement.querySelector(_userSelector) ??
          subtextElement.querySelector('a[href^="user?id="]');
      final String? user = userElement?.text.trim();

      final Element? postDateElement =
          subtextElement.querySelector(_ageSelector) ??
          subtextElement.querySelector('.age');

      final int? timestamp = _timestamp(postDateElement);

      final Element? cmtCountElement = subtextElement
          .querySelectorAll(_cmtCountSelector)
          .lastOrNull;
      final String cmtCountStr =
          cmtCountElement?.nodes.firstOrNull?.text
              ?.split('\u{00A0}')
              .firstOrNull ??
          '';
      final int cmtCount = int.tryParse(cmtCountStr) ?? 0;

      final Element? titlelineElement = titleElement.querySelector(
        _titlelineSelector,
      );
      final String title = titlelineElement?.nodes.firstOrNull?.text ?? '';
      final String url = titlelineElement?.attributes['href'] ?? '';

      final Element? ptElement = subtextElement.querySelector(_pointSelector);

      final String? pointsStr = ptElement?.nodes.firstOrNull?.text;
      final int? points = int.tryParse(pointsStr?.split(' ').firstOrNull ?? '');

      Story story = Story(
        id: id,
        time: timestamp ?? 0,
        score: points ?? 0,
        by: user ?? '',
        text: '',
        kids: const <int>[],
        hidden: false,
        descendants: cmtCount,
        title: title,
        type: 'story',
        url: storyType == StoryType.ask || url.startsWith('item?id=')
            ? '$_itemBaseUrl$id'
            : url,
        parts: const <int>[],
      );

      // Web-only feeds load the full text when the thread opens.
      if (!storyType.isWebOnly &&
          (timestamp == null ||
              url.isEmpty ||
              url.contains('item?id=') ||
              title.contains('Launch HN:') ||
              title.contains('Ask HN:'))) {
        final Story? fallbackStory = await _hackerNewsRepository
            .fetchStory(id: id)
            .timeout(AppDurations.fiveSeconds);
        if (fallbackStory != null) {
          story = fallbackStory;
        }
      }

      yield story;
    }
    // Space out consecutive page requests to avoid rate limiting.
    if (titles.isNotEmpty) await Future<void>.delayed(AppDurations.twoSeconds);
    _completeListPage(storyType, page, document);
  }

  static const String _favoritesBaseUrl =
      'https://news.ycombinator.com/favorites?id=';
  static const String _aThingSelector = '#hnmain .athing';

  Future<Iterable<int>> fetchFavorites({required String of}) async {
    final bool isOnWifi = await _isOnWifi;
    final String username = of;
    final List<int> allIds = <int>[];
    int page = 1;
    const int maxPage = 2;

    Future<Iterable<int>> fetchIds(int page, {bool isComment = false}) async {
      try {
        final Uri url = Uri.parse(
          '''$_favoritesBaseUrl$username${isComment ? '&comments=t' : ''}&p=$page''',
        );
        final Response<String> response =
            await (isOnWifi ? _dioForComments : _dio).getUri<String>(url);

        /// Due to rate limiting, we have a short break here.
        await Future<void>.delayed(AppDurations.twoSeconds);

        final Document document = parse(response.data);
        final List<Element> elements = document.querySelectorAll(
          _aThingSelector,
        );
        final Iterable<int> parsedIds = elements
            .map((Element e) => int.tryParse(e.id))
            .nonNulls;
        return parsedIds;
      } on DioException catch (e) {
        if (_rateLimitedStatusCode.contains(e.response?.statusCode)) {
          logError('error fetching favorites on page $page: $e');
          throw RateLimitedException(e.response?.statusCode);
        }
        rethrow;
      }
    }

    Iterable<int> ids;
    while (page <= maxPage) {
      ids = await fetchIds(page);
      if (ids.isEmpty) {
        break;
      }
      allIds.addAll(ids);
      page++;
    }

    page = 1;
    while (page <= maxPage) {
      ids = await fetchIds(page, isComment: true);
      if (ids.isEmpty) {
        break;
      }
      allIds.addAll(ids);
      page++;
    }

    return allIds;
  }

  static const String _itemBaseUrl = 'https://news.ycombinator.com/item?id=';

  String get _athingComtrSelector =>
      _remoteConfigCubit.state.athingComtrSelector;

  String get _commentTextSelector =>
      _remoteConfigCubit.state.commentTextSelector;

  String get _commentHeadSelector =>
      _remoteConfigCubit.state.commentHeadSelector;

  String get _commentAgeSelector => _remoteConfigCubit.state.commentAgeSelector;

  String get _commentIndentSelector =>
      _remoteConfigCubit.state.commentIndentSelector;

  /// The marker Hacker News prints in the head of a dead comment. It is only
  /// present on pages requested by a user who turned on showdead.
  static const String _deadMarker = '[dead]';

  /// The login link of the top bar, which a logged in user does not get.
  static const String _loginLinkSelector =
      '.pagetop a[href^="login"], .pagetop a[href^="/login"]';

  /// Shares account and item states without passing on authorization tokens.
  final StreamController<ThreadVouches> _threadVouches =
      StreamController<ThreadVouches>.broadcast();

  /// Includes vouches made on the website without fetching extra pages.
  Stream<ThreadVouches> get threadVouches => _threadVouches.stream;

  /// Publishes vouches only when the page identifies the signed-in reader.
  void _readVouches(Document page) {
    final String? username = page.querySelector('.pagetop a#me')?.text.trim();
    if (username == null || username.isEmpty) return;
    // The action HN offers tells us the current state. Missing links can
    // mean the user is no longer eligible, so leave those items alone.
    final Map<int, bool> vouched = <int, bool>{
      for (final VouchLink link in VouchLink.fromPage(page))
        link.id: link.unvouch,
    };
    if (vouched.isNotEmpty) {
      _threadVouches.add((username: username, vouched: vouched));
    }
  }

  /// Fetches the comments of [item] from its Hacker News page.
  ///
  /// When [cookie] holds the session of a user who has showdead turned on in
  /// their Hacker News profile, the page includes dead comments with their
  /// text and they are yielded with [Comment.dead] set. A request carrying
  /// [cookie] is never cached and never leaves for the fallback backend.
  ///
  /// If Hacker News returns a signed-out page, the rest of this thread loads
  /// anonymously without changing the saved session.
  Stream<Comment> fetchCommentsStream(Item item, {String? cookie}) async* {
    final bool isOnWifi = await _isOnWifi;
    // A signed-out response affects only the remaining pages of this thread.
    String? pageCookie = cookie;
    final int itemId = item.id;
    final int? descendants = item is Story ? item.descendants : null;
    int parentTextCount = 0;

    // Read vouch links before extracting the comment rows from each page.
    Future<Iterable<Element>> fetchElements(int page) async {
      try {
        final Uri url = Uri.parse('$_itemBaseUrl$itemId&p=$page');
        final Options option = Options(
          headers: <String, String>{
            ..._headers,
            HttpHeaders.cookieHeader: ?pageCookie,
          },
          persistentConnection: true,
          // Never forward a session cookie to a redirect destination.
          followRedirects: pageCookie == null,
        );

        /// Be more conservative while user is on wifi.
        final Response<String> response =
            await (isOnWifi ? _dioForComments : _dio).getUri<String>(
              url,
              options: option,
            );

        final String data = response.data ?? '';

        if (page == 1) {
          parentTextCount = 'parent'.allMatches(data).length;
        }

        final Document document = parse(data);

        if (pageCookie != null) {
          if (document.querySelector(_loginLinkSelector) != null) {
            pageCookie = null;
          } else {
            _readVouches(document);
          }
        }

        final List<Element> elements = document.querySelectorAll(
          _athingComtrSelector,
        );
        return elements;
      } on DioException catch (e) {
        final int statusCode = e.response?.statusCode ?? 0;

        logError('error($statusCode) fetching comments on page $page: $e');

        if (statusCode == HttpStatus.tooManyRequests) {
          final String retryAfter =
              e.response?.headers.value(HttpHeaders.retryAfterHeader) ?? '';
          final int retryAfterInSeconds = int.tryParse(retryAfter) ?? 0;
          final DateTime retryAfterDate = DateTime.now().add(
            Duration(seconds: retryAfterInSeconds),
          );
          if (retryAfterInSeconds > 0) {
            throw TooManyRequestsException(retryAfter: retryAfterDate);
          }
        }

        if (_rateLimitedStatusCode.contains(statusCode)) {
          throw RateLimitedWithFallbackException(statusCode);
        }

        rethrow;
      }
    }

    if (descendants == 0 && item.kids.isEmpty) return;

    final Set<int> fetchedCommentIds = <int>{};

    /// Dead comments are not part of a story's comment count.
    int liveCommentCount = 0;
    int page = 1;
    Iterable<Element> elements = await fetchElements(page);
    final Map<int, int> indentToParentId = <int, int>{};

    if (item is Story && item.descendants > 0 && elements.isEmpty) {
      throw ParsingException(itemId: itemId);
    }

    while (elements.isNotEmpty) {
      for (final Element element in elements) {
        /// Get comment id.
        final String cmtIdString = element.attributes['id'] ?? '';
        final int? cmtId = int.tryParse(cmtIdString);

        /// Get comment text.
        final Element? cmtTextElement = element.querySelector(
          _commentTextSelector,
        );
        final String parsedText = await compute(
          HtmlUtils.parseHtml,
          cmtTextElement?.innerHtml ?? '',
        );

        /// Get comment author.
        final Element? cmtHeadElement = element.querySelector(
          _commentHeadSelector,
        );
        final String? cmtAuthor = cmtHeadElement?.text;
        final bool isDead =
            (cmtHeadElement?.parent ?? element.querySelector('.comhead'))?.text
                .contains(_deadMarker) ??
            false;

        /// Get comment age.
        final Element? cmtAgeElement = element.querySelector(
          _commentAgeSelector,
        );
        final String? ageString = cmtAgeElement?.attributes['title']
            ?.split(' ')
            .firstOrNull;

        final int? timestamp = ageString == null
            ? null
            : DateTime.parse(
                ageString,
              ).copyWith(isUtc: true).millisecondsSinceEpoch;

        /// Get comment indent.
        final Element? cmtIndentElement = element.querySelector(
          _commentIndentSelector,
        );
        final String? indentString = cmtIndentElement?.attributes['indent'];
        final int indent = indentString == null
            ? 0
            : (int.tryParse(indentString) ?? 0);

        indentToParentId[indent] = cmtId ?? 0;
        final int parentId = indentToParentId[indent - 1] ?? -1;

        final Comment cmt = Comment(
          id: cmtId ?? 0,
          time: timestamp ?? 0,
          parent: parentId,
          score: 0,
          by: cmtAuthor ?? '',
          text: parsedText,
          kids: const <int>[],
          dead: isDead,
          deleted: false,
          hidden: false,
          level: indent,
          isFromCache: false,
        );

        /// Skip any comment with no valid id or timestamp.
        if (cmt.id == 0 || timestamp == 0) {
          continue;
        }

        /// Duplicate comment means we are done fetching all the comments.
        if (fetchedCommentIds.contains(cmt.id)) return;

        fetchedCommentIds.add(cmt.id);
        if (!isDead) liveCommentCount++;
        yield cmt;
      }

      /// If we didn't successfully got any comment on first page,
      /// and we are sure there are comments there based on the count of
      /// 'parent' text, then this might be a parsing error and possibly is
      /// caused by HN changing their HTML structure, therefore here we
      /// throw an error so that we can fallback to use API instead.
      if (page == 1 && parentTextCount > 0 && fetchedCommentIds.isEmpty) {
        throw ParsingException(itemId: itemId);
      }

      if (descendants != null && liveCommentCount >= descendants) {
        return;
      }

      /// Due to rate limiting, we have a short break here.
      await Future<void>.delayed(AppDurations.twoSeconds);

      page++;
      elements = await fetchElements(page);
    }
  }

  static Future<bool> get _isOnWifi async {
    final List<ConnectivityResult> status = await Connectivity()
        .checkConnectivity();
    return status.contains(ConnectivityResult.wifi);
  }

  @override
  String get logIdentifier => 'HackerNewsWebRepository';
}
