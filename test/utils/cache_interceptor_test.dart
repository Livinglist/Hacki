import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';

import '../mocks/mocks.dart';

void main() {
  late Dio dio;
  late int served;

  setUp(() {
    locator.registerSingleton<Logger>(MockLogger());
    served = 0;
    dio = Dio()
      ..interceptors.addAll(<Interceptor>[
        CacheInterceptor(),
        InterceptorsWrapper(
          onRequest:
              (RequestOptions options, RequestInterceptorHandler handler) {
                served++;
                final bool hasSession = options.headers.containsKey(
                  HttpHeaders.cookieHeader,
                );
                handler.resolve(
                  Response<String>(
                    requestOptions: options,
                    statusCode: HttpStatus.ok,
                    data: hasSession ? 'personal' : 'public',
                  ),
                  true,
                );
              },
        ),
      ]);
  });

  tearDown(() async {
    dio.close(force: true);
    await locator.reset();
  });

  Future<String?> get(String url, {String? cookie}) async {
    final Response<String> response = await dio.get<String>(
      url,
      options: Options(
        headers: <String, String>{HttpHeaders.cookieHeader: ?cookie},
      ),
    );
    return response.data;
  }

  test('anonymous responses are served from the cache', () async {
    const String url = 'https://news.ycombinator.com/item?id=101&p=1';

    expect(await get(url), 'public');
    expect(await get(url), 'public');
    expect(served, 1);
  });

  test('chronological lists bypass the story cache', () async {
    final int index = dio.interceptors.indexWhere(
      (Interceptor interceptor) => interceptor is CacheInterceptor,
    );
    dio.interceptors[index] = StoryCacheInterceptor();
    for (final String path in <String>[
      'newest',
      'asknew',
      'shownew',
      'noobstories',
      'noobcomments',
    ]) {
      final String url = 'https://news.ycombinator.com/$path';
      await get(url);
      await get(url);
    }
    expect(served, 10);
  });

  test('a response for a session is never given to anyone else', () async {
    const String url = 'https://news.ycombinator.com/item?id=102&p=1';

    expect(await get(url, cookie: 'user=session'), 'personal');
    expect(await get(url), 'public');
    expect(served, 2);
  });

  test('a request with a session is never answered from the cache', () async {
    const String url = 'https://news.ycombinator.com/item?id=103&p=1';

    expect(await get(url), 'public');
    expect(await get(url, cookie: 'user=session'), 'personal');
    expect(await get(url, cookie: 'user=session'), 'personal');
    expect(served, 3);
  });
}
