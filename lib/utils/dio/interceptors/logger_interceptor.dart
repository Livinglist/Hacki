import 'dart:io';

import 'package:dio/dio.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';

/// Debug logger for Hacker News web requests.
///
/// A request carrying a `Cookie` header can expose a signed-in session.
/// The filter skips the request, its response and any associated error.
class LoggerInterceptor extends PrettyDioLogger {
  /// Enables header logging only for requests without a session cookie.
  LoggerInterceptor()
    : super(
        filter: (RequestOptions options, FilterArgs args) =>
            !options.headers.containsKey(HttpHeaders.cookieHeader),
        requestHeader: true,
        requestBody: true,
        responseBody: false,
        responseHeader: true,
        error: true,
        compact: true,
        maxWidth: 90,
      );
}
