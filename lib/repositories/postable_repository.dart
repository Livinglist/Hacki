/// @docImport 'package:hacki/repositories/post_repository.dart';
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/repositories/auth_repository.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart';
import 'package:material_ui/material_ui.dart';

enum _SessionFailure { expired, captcha }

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

  /// Reads a form or action link before submitting anything to Hacker News.
  ///
  /// Only this read may be retried with a renewed cookie. The new page
  /// supplies the authorization token for that session.
  @protected
  Future<({Document page, String cookie})?> readActionPage(
    Uri uri,
    AuthRepository auth,
  ) async {
    String? cookie = await auth.sessionCookie();
    bool renewed = false;
    while (cookie != null) {
      final Response<String> response = await dio.getUri<String>(
        uri,
        options: sessionOptions(cookie),
      );
      final Document page = parse(response.data ?? '');
      final _SessionFailure? failure = _sessionFailure(response, page);
      if (failure == null) {
        if (response.statusCode != HttpStatus.ok) return null;
        return (page: page, cookie: cookie);
      }
      if (renewed || failure == _SessionFailure.captcha) {
        await auth.invalidateSession(cookie);
        return null;
      }
      cookie = await auth.renewSession(cookie);
      renewed = true;
    }
    return null;
  }

  /// Handles a rejected session after the action has already been sent.
  ///
  /// Renew the session for the next action, but leave retries to the user.
  /// Replaying a request could duplicate a reply or reuse an old token.
  @protected
  Future<bool> rejectedAction(
    Response<String> response,
    String cookie,
    AuthRepository auth,
  ) async {
    final _SessionFailure? failure = _sessionFailure(
      response,
      parse(response.data ?? ''),
    );
    if (failure == null) return false;
    if (failure == _SessionFailure.captcha) {
      await auth.invalidateSession(cookie);
    } else {
      await auth.renewSession(cookie);
    }
    return true;
  }

  @protected
  bool requiresLogin(Response<String> response, Document page) =>
      _sessionFailure(response, page) != null;

  _SessionFailure? _sessionFailure(Response<String> response, Document page) {
    final String? location = response.headers.value(HttpHeaders.locationHeader);
    final String? path = location == null ? null : Uri.tryParse(location)?.path;
    if (path == 'captcha' ||
        path == '/captcha' ||
        page.querySelector('input[name="captcha"], .g-recaptcha, .h-captcha') !=
            null) {
      return _SessionFailure.captcha;
    }
    if (path == 'login' ||
        path == '/login' ||
        page.querySelector(
              '.pagetop a[href^="login"], .pagetop a[href^="/login"], '
              'input[type="password"][name="pw"]',
            ) !=
            null) {
      return _SessionFailure.expired;
    }
    return null;
  }
}
