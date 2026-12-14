import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/post_repository.dart';
import 'package:hacki/repositories/postable_repository.dart';
import 'package:hacki/repositories/preference_repository.dart';

/// [AuthRepository] if for logging user in/out and performing actions
/// that require a logged in user such as [flag], [vouch], [favorite],
/// [upvote], and [downvote].
///
/// For posting actions such as posting a comment, see [PostRepository].
class AuthRepository extends PostableRepository with Loggable {
  AuthRepository({super.dio, PreferenceRepository? preferenceRepository})
    : _preferenceRepository =
          preferenceRepository ?? locator.get<PreferenceRepository>();

  final PreferenceRepository _preferenceRepository;

  /// How long to wait after a failed attempt before asking Hacker News for a
  /// session again. Repeated failed logins get an address challenged.
  static const Duration _sessionRetryDelay = Duration(minutes: 5);
  static const String _sessionCookieName = 'user';

  String? _sessionUsername;
  String? _sessionCookie;
  DateTime? _sessionFailedAt;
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
      _clearSession();
      try {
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
    _clearSession();
    await _preferenceRepository.removeAuth();
  }

  /// The logged in user's Hacker News session as a `Cookie` header value, or
  /// null if no one is logged in or Hacker News did not grant a session.
  ///
  /// Pages requested with it are rendered the way that user sees them on the
  /// website, which is the only place the text of dead comments is published.
  /// The session is kept in memory for as long as the app runs, so the user's
  /// password is sent at most once per launch for this purpose.
  Future<String?> sessionCookie() async {
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;

    if (username == null || password == null) {
      _clearSession();
      return null;
    }

    if (_sessionUsername != username) {
      _clearSession();
      _sessionUsername = username;
    }

    if (_sessionCookie != null) return _sessionCookie;

    final DateTime? failedAt = _sessionFailedAt;
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < _sessionRetryDelay) {
      return null;
    }

    return _pendingSession ??= _requestSession(
      username: username,
      password: password,
    ).whenComplete(() => _pendingSession = null);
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

    // The user may have logged out or switched account in the meantime.
    if (_sessionUsername != username) return null;

    if (cookie == null) {
      _sessionFailedAt = DateTime.now();
    } else {
      _sessionCookie = cookie;
    }

    return cookie;
  }

  void _clearSession() {
    _sessionUsername = null;
    _sessionCookie = null;
    _sessionFailedAt = null;
  }

  Future<bool> flag({required int id, required bool flag}) async {
    final Uri uri = Uri.https(authority, 'flag');
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;
    final PostDataMixin data = FlagPostData(
      acct: username!,
      pw: password!,
      id: id,
      un: flag ? null : 't',
    );

    return performDefaultPost(uri, data);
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
