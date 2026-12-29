/// @docImport 'package:hacki/repositories/post_repository.dart';
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/repositories/auth_repository.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart';
import 'package:material_ui/material_ui.dart';

/// The sign-in requirement detected in a Hacker News response.
///
/// An expired session may be renewed using a saved password. A CAPTCHA
/// requires the user to complete the challenge on Hacker News.
enum _SessionFailure { expired, captcha }

/// The Hacker News client shared by [AuthRepository] and [PostRepository].
class PostableRepository {
  /// Creates a direct client for login and posting requests.
  ///
  /// These requests can carry a password or session cookie. Send them
  /// directly to Hacker News and never through the fallback backend.
  PostableRepository({Dio? dio, this.authority = 'news.ycombinator.com'})
    : dio = dio ?? Dio();

  /// The HTTP client used for both the form read and the resulting action.
  @protected
  final Dio dio;

  /// The trusted host for HTTPS requests that carry Hacker News credentials.
  @protected
  final String authority;

  /// Request options for a single session [cookie] in HTTP header format.
  ///
  /// Keep redirects visible so callers can check the destination before
  /// deciding whether a write succeeded or another sign-in is needed.
  @protected
  Options sessionOptions(String cookie) => Options(
    headers: <String, String>{HttpHeaders.cookieHeader: cookie},
    connectTimeout: AppDurations.tenSeconds,
    receiveTimeout: AppDurations.tenSeconds,
    responseType: ResponseType.plain,
    followRedirects: false,
    // Hacker News can show a login form or redirect to one.
    validateStatus: (int? status) =>
        status == HttpStatus.ok || status == HttpStatus.found,
  );

  /// Reads a form or action page at [uri] using the session from [auth].
  ///
  /// Returns the page together with the cookie that fetched its tokens.
  /// Only this read may be retried with a renewed cookie. The new page
  /// supplies the authorization token for that session. Returns null if
  /// no session is available or the final response requests sign-in or
  /// redirects elsewhere.
  @protected
  Future<({Document page, String cookie})?> readActionPage(
    Uri uri,
    AuthRepository auth,
  ) async {
    String? cookie = await auth.sessionCookie();
    // Limit each page read to one renewal even if the new cookie also fails.
    bool renewed = false;
    while (cookie != null) {
      final Response<String> response = await dio.getUri<String>(
        uri,
        options: sessionOptions(cookie),
      );
      final Document page = parse(response.data ?? '');
      // A signed-out item page can still include the reply form.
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
  /// Returns true when [response] indicates a login or CAPTCHA challenge.
  /// [auth] can try to renew an expired [cookie] for the next action.
  /// Leave retries to the user. Replaying a request could duplicate a
  /// reply or reuse an old token.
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

  /// Whether [response] or its parsed [page] asks the user to sign in.
  ///
  /// Checking a candidate web login must leave the saved session untouched.
  @protected
  bool requiresLogin(Response<String> response, Document page) =>
      _sessionFailure(response, page) != null;

  /// The login or CAPTCHA indicated by the redirect or HTML, if present.
  _SessionFailure? _sessionFailure(Response<String> response, Document page) {
    // A redirect can include a return URL in the query string.
    final String? location = response.headers.value(HttpHeaders.locationHeader);
    final String? path = location == null ? null : Uri.tryParse(location)?.path;
    // A CAPTCHA can share a page with the password field. Check it first
    // so a challenge never prompts an automatic password retry.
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
