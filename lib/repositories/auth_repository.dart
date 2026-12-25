import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/post_repository.dart';
import 'package:hacki/repositories/postable_repository.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:html/dom.dart' show Document, Element;
import 'package:html/parser.dart';

/// [AuthRepository] if for logging user in/out and performing actions
/// that require a logged in user such as [flag], [vouch], [favorite],
/// [upvote], and [downvote].
///
/// For posting actions such as posting a comment, see [PostRepository].
class AuthRepository extends PostableRepository with Loggable {
  AuthRepository({
    super.dio,
    PreferenceRepository? preferenceRepository,
    RemoteConfigState Function()? remoteConfig,
  }) : _preferenceRepository =
           preferenceRepository ?? locator.get<PreferenceRepository>(),
       _remoteConfig = remoteConfig ?? RemoteConfigState.init;

  final PreferenceRepository _preferenceRepository;
  final RemoteConfigState Function() _remoteConfig;

  /// The shortest time between two logins made to get a session. Frequent
  /// logins get an address challenged with a captcha.
  static const Duration _sessionRetryDelay = Duration(minutes: 5);
  static const String _sessionCookieName = 'user';

  String? _sessionUsername;
  String? _sessionCookie;
  DateTime? _sessionRequestedAt;
  Future<String?>? _pendingSession;

  Future<bool> get loggedIn async => _preferenceRepository.loggedIn;

  Future<String?> get username async => _preferenceRepository.username;

  Future<String?> get password async => _preferenceRepository.password;

  Future<bool> login({
    required String username,
    required String password,
  }) async {
    final Uri uri = Uri.https(authority, 'login');
    final PostDataMixin data = LoginPostData(
      acct: username,
      pw: password,
      goto: 'news',
    );

    final bool success = await performDefaultPost(uri, data);

    if (success) {
      _forgetSession();
      try {
        await _preferenceRepository.removeSessionCookie();
        await _preferenceRepository.setAuth(
          username: username,
          password: password,
        );
      } catch (e) {
        logError(e);
        return false;
      }
    }

    return success;
  }

  Future<bool> hasLoggedIn() => _preferenceRepository.loggedIn;

  Future<void> logout() async {
    _forgetSession();
    await _preferenceRepository.removeAuth();
  }

  /// The logged in user's Hacker News session as a `Cookie` header value, or
  /// null if no one is logged in or Hacker News did not grant a session.
  ///
  /// Pages requested with it are rendered the way that user sees them on the
  /// website, which is the only place the text of dead comments is published.
  ///
  /// The session is saved on the device and reused across launches, so the
  /// app only logs in for it when none is saved or after the saved one was
  /// reported expired with [invalidateSession], and never more often than
  /// once per [_sessionRetryDelay].
  Future<String?> sessionCookie() async {
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;

    if (username == null || password == null) {
      _forgetSession();
      return null;
    }

    if (_sessionUsername != username) {
      _forgetSession();
      _sessionUsername = username;
    }

    if (_sessionCookie != null) return _sessionCookie;

    return _pendingSession ??= _loadSession(
      username: username,
      password: password,
    ).whenComplete(() => _pendingSession = null);
  }

  /// Reports that Hacker News no longer accepts [cookie], so that the next
  /// call to [sessionCookie] asks for a new session.
  Future<void> invalidateSession(String cookie) async {
    if (_sessionCookie != cookie) return;

    _sessionCookie = null;
    try {
      await _preferenceRepository.removeSessionCookie();
    } on Exception catch (e) {
      logError('failed to remove the expired session: ${e.runtimeType}');
    }
  }

  Future<String?> _loadSession({
    required String username,
    required String password,
  }) async {
    String? cookie;

    try {
      cookie = await _preferenceRepository.sessionCookie(username: username);
    } on Exception catch (e) {
      logError('failed to read the saved session: ${e.runtimeType}');
    }

    if (cookie == null) {
      final DateTime? requestedAt = _sessionRequestedAt;
      if (requestedAt != null &&
          DateTime.now().difference(requestedAt) < _sessionRetryDelay) {
        return null;
      }

      _sessionRequestedAt = DateTime.now();
      cookie = await _requestSession(username: username, password: password);

      // The user may have logged out or switched account in the meantime.
      if (cookie == null || _sessionUsername != username) return null;

      try {
        await _preferenceRepository.setSessionCookie(
          username: username,
          cookie: cookie,
        );
      } on Exception catch (e) {
        logError('failed to save the session: ${e.runtimeType}');
      }
    }

    if (_sessionUsername != username) return null;

    return _sessionCookie = cookie;
  }

  Future<String?> _requestSession({
    required String username,
    required String password,
  }) async {
    String? cookie;

    try {
      final Response<void> response = await performPost<void>(
        Uri.https(authority, 'login'),
        LoginPostData(acct: username, pw: password, goto: 'news'),
        validateStatus: (int? status) => status == HttpStatus.found,
      );

      for (final String value
          in response.headers[HttpHeaders.setCookieHeader] ??
              const <String>[]) {
        final Cookie parsed = Cookie.fromSetCookieValue(value);
        if (parsed.name == _sessionCookieName && parsed.value.isNotEmpty) {
          cookie = '${parsed.name}=${parsed.value}';
        }
      }
    } on Exception catch (e) {
      // The error can describe the request, which carries the password.
      logError('failed to get a session: ${e.runtimeType}');
    }

    return cookie;
  }

  /// Forgets the session held in memory, along with when it was asked for.
  void _forgetSession() {
    _sessionUsername = null;
    _sessionCookie = null;
    _sessionRequestedAt = null;
  }

  /// Flags [id] or removes the user's flag when [unflag] is true.
  ///
  /// Returns true only when Hacker News confirms the requested state.
  Future<bool> flag({required int id, bool unflag = false}) async {
    final String? cookie = await sessionCookie();
    if (cookie == null) return false;

    final RemoteConfigState config = _remoteConfig();
    final Options options = Options(
      headers: <String, String>{HttpHeaders.cookieHeader: cookie},
      connectTimeout: AppDurations.tenSeconds,
      receiveTimeout: AppDurations.tenSeconds,
      followRedirects: false,
      validateStatus: (int? status) =>
          status == HttpStatus.ok || status == HttpStatus.found,
    );
    final Uri item = Uri.https(authority, 'item', <String, String>{
      'id': id.toString(),
    });

    Future<({String auth, bool flagged})?> readFlag() async {
      final Response<String> response = await dio.getUri<String>(
        item,
        options: options,
      );
      final Document page = parse(response.data ?? '');
      if (page.querySelector(config.loginLinkSelector) != null) {
        await invalidateSession(cookie);
        return null;
      }

      // A broad selector can also match other actions or flags for replies.
      for (final Element link in page.querySelectorAll(
        config.flagLinkSelector,
      )) {
        final Uri? uri = Uri.tryParse(link.attributes['href'] ?? '');
        if (uri == null ||
            uri.hasScheme ||
            uri.hasAuthority ||
            (uri.path != 'flag' && uri.path != '/flag') ||
            uri.queryParameters['id'] != id.toString()) {
          continue;
        }
        final String? auth = uri.queryParameters['auth'];
        if (auth == null || auth.isEmpty) continue;
        return (auth: auth, flagged: uri.queryParameters.containsKey('un'));
      }
      return null;
    }

    try {
      final ({String auth, bool flagged})? current = await readFlag();
      if (current == null) return false;
      final bool shouldBeFlagged = !unflag;
      if (current.flagged == shouldBeFlagged) return true;

      // A redirect alone doesn't prove that Hacker News changed the flag.
      final Uri action = Uri.https(authority, 'flag', <String, String>{
        'id': id.toString(),
        'auth': current.auth,
        if (unflag) 'un': 't',
        'goto': 'item?id=$id',
      });
      await dio.getUri<void>(action, options: options);
      return (await readFlag())?.flagged == shouldBeFlagged;
    } on DioException catch (e) {
      // The request URL contains the user's authorization token.
      logError('failed to update flag on $id: ${e.runtimeType}');
      return false;
    }
  }

  /// Vouches for a dead item so that it may be restored. Hacker News only
  /// accepts vouches from users with enough karma.
  Future<bool> vouch({required int id}) async {
    final Uri uri = Uri.https(authority, 'vouch');
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;

    if (username == null || password == null) {
      return false;
    }

    final PostDataMixin data = VotePostData(
      acct: username,
      pw: password,
      id: id,
      how: 'up',
    );

    return performDefaultPost(uri, data);
  }

  Future<bool> favorite({required int id, required bool favorite}) async {
    final Uri uri = Uri.https(authority, 'fave');
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;
    final PostDataMixin data = FavoritePostData(
      acct: username!,
      pw: password!,
      id: id,
      un: favorite ? null : 't',
    );

    return performDefaultPost(uri, data);
  }

  Future<bool> upvote({required int id, required bool upvote}) async {
    final Uri uri = Uri.https(authority, 'vote');
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;
    final PostDataMixin data = VotePostData(
      acct: username!,
      pw: password!,
      id: id,
      how: upvote ? 'up' : 'un',
    );

    return performDefaultPost(uri, data);
  }

  Future<bool> downvote({required int id, required bool downvote}) async {
    final Uri uri = Uri.https(authority, 'vote');
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;
    final PostDataMixin data = VotePostData(
      acct: username!,
      pw: password!,
      id: id,
      how: downvote ? 'down' : 'un',
    );

    return performDefaultPost(uri, data);
  }

  @override
  String get logIdentifier => 'AuthRepository';
}
