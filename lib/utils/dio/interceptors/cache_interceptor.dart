import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/dio/cached_response.dart';
import 'package:hacki/models/models.dart';

class StoryCacheInterceptor extends CacheInterceptor {
  StoryCacheInterceptor() : super(maxStale: AppDurations.threeMinutes);

  static final Set<String> _uncachedPaths = <String>{
    StoryType.latest.webPathParam,
    StoryType.showNew.webPathParam,
    StoryType.askNew.webPathParam,
    StoryType.noobStories.webPathParam,
    StoryType.noobComments.webPathParam,
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final String path = options.uri.pathSegments.firstOrNull ?? '';
    if (_uncachedPaths.contains(path)) {
      handler.next(options);
    } else {
      await super.onRequest(options, handler);
    }
  }
}

class CacheInterceptor extends Interceptor with Loggable {
  CacheInterceptor({Duration? maxStale})
    : _maxStale = maxStale ?? _defaultMaxStale;

  static const Duration _defaultMaxStale = AppDurations.twoMinutes;
  static final Map<String, CachedResponse<dynamic>> _cache =
      <String, CachedResponse<dynamic>>{};

  final Duration _maxStale;

  /// A page requested with the user's session is personal to that user, and
  /// the cache is keyed by URL alone, so such a request must neither be
  /// answered from the cache nor stored for an anonymous request to find.
  static bool _hasSession(RequestOptions options) => options.headers.keys.any(
    (String key) => key.toLowerCase() == HttpHeaders.cookieHeader,
  );

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_hasSession(options)) {
      return handler.next(options);
    }

    final String key = options.uri.toString();
    final CachedResponse<dynamic>? cachedResponse = _cache[key];
    final bool isCacheValid =
        cachedResponse != null &&
        DateTime.now().difference(cachedResponse.setDateTime).inSeconds <
            _maxStale.inSeconds;

    logDebug('''
has cache: ${_cache.containsKey(key)}
is cache valid: $isCacheValid
url: $key''');

    if (isCacheValid) {
      return handler.resolve(cachedResponse);
    }

    return handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final String key = response.requestOptions.uri.toString();

    if (response.statusCode == HttpStatus.ok &&
        !_hasSession(response.requestOptions)) {
      final CachedResponse<dynamic> cachedResponse =
          CachedResponse<dynamic>.fromResponse(response);
      _cache[key] = cachedResponse;
    }

    return handler.next(response);
  }

  @override
  String get logIdentifier => 'CacheInterceptor';
}
