/// @docImport 'package:hacki/repositories/auth_repository.dart';
/// @docImport 'package:hacki/repositories/post_repository.dart';
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/constants.dart';
import 'package:html/dom.dart' show Document;
import 'package:material_ui/material_ui.dart';

/// The Hacker News client shared by [AuthRepository] and [PostRepository].
class PostableRepository {
  // Login and posting requests can carry a password or session cookie.
  // Send them directly to Hacker News and never through the fallback backend.
  PostableRepository({Dio? dio, this.authority = 'news.ycombinator.com'})
    : dio = dio ?? Dio();

  @protected
  final Dio dio;

  @protected
  final String authority;

  @protected
  Options sessionOptions(String cookie) => Options(
    headers: <String, String>{HttpHeaders.cookieHeader: cookie},
    connectTimeout: AppDurations.tenSeconds,
    receiveTimeout: AppDurations.tenSeconds,
    responseType: ResponseType.plain,
    followRedirects: false,
    validateStatus: (int? status) =>
        status == HttpStatus.ok || status == HttpStatus.found,
  );

  @protected
  bool requiresLogin(Response<String> response, Document page) {
    final String? location = response.headers.value(HttpHeaders.locationHeader);
    final String? path = location == null ? null : Uri.tryParse(location)?.path;
    return path == 'login' ||
        path == '/login' ||
        path == 'captcha' ||
        path == '/captcha' ||
        page.querySelector(
              '.pagetop a[href^="login"], .pagetop a[href^="/login"], '
              'input[type="password"][name="pw"], input[name="captcha"], '
              '.g-recaptcha, .h-captcha',
            ) !=
            null;
  }
}
