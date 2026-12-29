/// @docImport 'package:hacki/repositories/post_repository.dart';
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/postable_repository.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:html/dom.dart' show Document, Element;
import 'package:html/parser.dart';

/// [AuthRepository] handles [login], [logout], and actions that require a
/// signed-in user, including [flag], [vouch], [favorite], [upvote], and
/// [downvote].
///
/// Both [login] and [loginWithCookie] save the session for future app launches.
/// For posting comments, submitting stories, and editing items, see
/// [PostRepository].
class AuthRepository extends PostableRepository with Loggable {
  AuthRepository({super.dio, PreferenceRepository? preferenceRepository})
    : _preferenceRepository =
          preferenceRepository ?? locator.get<PreferenceRepository>();

  final PreferenceRepository _preferenceRepository;

  /// Minimum interval between attempts to restore a session with a saved
  /// password. Frequent logins can cause Hacker News to request a CAPTCHA.
  /// Only a subsequent user action can trigger another attempt.
  static const Duration _sessionRetryDelay = Duration(minutes: 5);

  // A single cookie pair, with only RFC 6265 cookie octets in its value.
  static final RegExp _userCookie = RegExp(
    r'^user=[\x21\x23-\x2b\x2d-\x3a\x3c-\x5b\x5d-\x7e]+$',
  );
  final StreamController<String> _loginRequired =
      StreamController<String>.broadcast();

  /// Accounts that need to sign in again after an action fails.
  Stream<String> get loginRequired => _loginRequired.stream;

  // Ignore pending requests if the user logs out, switches accounts, or
  // replaces the session before the response arrives.
  int _generation = 0;
  String? _sessionUsername;
  String? _sessionCookie;
  DateTime? _sessionRequestedAt;
  bool _needsWebLogin = false;
  Future<String?>? _pendingSession;

  Future<bool> get loggedIn async => _preferenceRepository.loggedIn;

  Future<String?> get username async => _preferenceRepository.username;

  /// Saves the session and [password] after a successful native login.
  ///
  /// Only [sessionCookie] uses the saved password to restore a missing or
  /// expired session for an authenticated action.
  /// A CAPTCHA or a redirect without a user cookie leaves the login incomplete.
  /// Use the web form and [loginWithCookie] to complete a challenge.
  Future<bool> login({
    required String username,
    required String password,
  }) async {
    final int generation = _generation;
    try {
      final String? cookie = await _requestSession(
        username: username,
        password: password,
      );
      if (cookie == null || generation != _generation) return false;
      return await _saveLogin(username, cookie, password: password);
    } on DioException catch (e) {
      // The full error can include the request body with the user's password.
      logError('failed to log in: ${e.runtimeType}');
      return false;
    }
  }

  /// Returns the verified username after saving [cookie], or null on failure.
  ///
  /// The signed-in header on the Hacker News front page identifies the user.
  /// Set [expectedUser] to keep the same account during reauthentication.
  /// Web reauthentication preserves a native password saved for that account
  /// so a later session can still be renewed automatically.
  Future<String?> loginWithCookie(String cookie, {String? expectedUser}) async {
    if (!_userCookie.hasMatch(cookie)) return null;
    final int generation = _generation;
    try {
      final Response<String> response = await dio.getUri<String>(
        Uri.https(authority, 'news'),
        options: sessionOptions(cookie),
      );
      final Document page = parse(response.data ?? '');
      if (response.statusCode != HttpStatus.ok ||
          requiresLogin(response, page)) {
        return null;
      }
      final String? account = page
          .querySelector(
            '.pagetop a[href^="user?id="], .pagetop a[href^="/user?id="]',
          )
          ?.text
          .trim();
      if (account == null ||
          account.isEmpty ||
          (expectedUser != null && expectedUser != account) ||
          generation != _generation) {
        return null;
      }
      return await _saveLogin(account, cookie) ? account : null;
    } on DioException catch (e) {
      logError('failed to verify session: ${e.runtimeType}');
      return null;
    }
  }

  Future<bool> _saveLogin(
    String account,
    String cookie, {
    String? password,
  }) async {
    _forgetSession();
    final int generation = _generation;
    try {
      await _preferenceRepository.setAuth(
        username: account,
        cookie: cookie,
        password: password,
      );
      if (generation != _generation) return false;
      _sessionUsername = account;
      _sessionCookie = cookie;
      return true;
    } on Exception catch (e) {
      logError('failed to save login: ${e.runtimeType}');
      return false;
    }
  }

  Future<bool> hasLoggedIn() => _preferenceRepository.loggedIn;

  Future<void> logout() async {
    _forgetSession();
    await _preferenceRepository.removeAuth();
  }

  /// The active account's saved `Cookie` header value, or null if unavailable.
  ///
  /// Hacker News includes the text of dead comments on the signed-in user's
  /// thread page when they have enabled `showdead` in their profile.
  ///
  /// This lookup never contacts Hacker News or starts a login. Show Dead
  /// Comments can load the public thread anonymously if no session is saved.
  Future<String?> savedSessionCookie() async {
    final int generation = _generation;
    final String? account = await username;
    if (generation != _generation) return null;
    if (account == null) {
      if (_sessionUsername != null) _forgetSession();
      return null;
    }
    if (_sessionUsername != null && _sessionUsername != account) {
      _forgetSession();
    }
    _sessionUsername = account;
    if (_sessionCookie != null) return _sessionCookie;
    final int current = _generation;
    try {
      final String? saved = await _preferenceRepository.sessionCookie(
        username: account,
      );
      if (_generation != current) return null;
      return _sessionCookie ??= saved;
    } on Exception catch (e) {
      logError('failed to read the saved session: ${e.runtimeType}');
      return null;
    }
  }

  /// The `Cookie` header value for an action such as voting or replying, or
  /// null if no one is logged in or Hacker News did not grant a session.
  ///
  /// Reuses [savedSessionCookie] across launches. If the session is missing
  /// or was rejected and cleared by [invalidateSession], a native login can
  /// restore it with the saved password. This also covers upgrades from
  /// versions that saved only the password. Concurrent actions share one
  /// login attempt, and retries are limited by [_sessionRetryDelay].
  ///
  /// Listen to [loginRequired] to offer the web form when the user needs
  /// to sign in again.
  Future<String?> sessionCookie() async {
    final int generation = _generation;
    final String? cookie = await savedSessionCookie();
    final String? account = _sessionUsername;
    if (cookie != null || account == null) return cookie;
    if (generation != _generation) return null;
    return _pendingSession ??= _restoreSession(account, generation)
        .whenComplete(() {
          // An account switch may already have started another login.
          if (_generation == generation) _pendingSession = null;
        });
  }

  Future<String?> _restoreSession(String account, int generation) async {
    final DateTime? last = _sessionRequestedAt;
    // During the cooldown, offer the web form again only if Hacker News
    // refused the login or its cookie. A network failure needs no prompt.
    if (last != null && DateTime.now().difference(last) < _sessionRetryDelay) {
      if (_needsWebLogin) _loginRequired.add(account);
      return null;
    }
    final String? password = await _preferenceRepository.password;
    if (_generation != generation) return null;
    if (password == null) {
      _loginRequired.add(account);
      return null;
    }
    _sessionRequestedAt = DateTime.now();
    _needsWebLogin = false;
    final String? cookie;
    try {
      cookie = await _requestSession(username: account, password: password);
    } on DioException catch (e) {
      logError('failed to restore session: ${e.runtimeType}');
      return null;
    }
    if (_generation != generation) return null;
    if (cookie == null) {
      _needsWebLogin = true;
      _loginRequired.add(account);
      return null;
    }
    // Renew only the cookie. The native password stays in secure storage
    // across web reauthentication until the user logs out or switches accounts.
    try {
      await _preferenceRepository.setSessionCookie(
        username: account,
        cookie: cookie,
      );
    } on Exception catch (e) {
      logError('failed to save the session: ${e.runtimeType}');
    }
    if (_generation != generation) return null;
    return _sessionCookie = cookie;
  }

  /// Tries to renew a rejected [cookie] for the same account.
  ///
  /// A saved password can restore an expired session. Accounts without a
  /// saved password and CAPTCHA challenges require the interactive form.
  Future<String?> renewSession(String cookie) async {
    final String? account = _sessionUsername;
    if (cookie != _sessionCookie || account == null) return null;
    await invalidateSession(cookie, prompt: false);
    if (account != _sessionUsername) return null;
    final String? renewed = await sessionCookie();
    return account == _sessionUsername ? renewed : null;
  }

  /// Discards a [cookie] rejected by Hacker News only if it still belongs to
  /// the current session.
  ///
  /// [renewSession] sets [prompt] to false to try the saved password before
  /// asking the user to sign in. Optional thread reads never invalidate a
  /// session.
  Future<void> invalidateSession(String cookie, {bool prompt = true}) async {
    if (_sessionCookie != cookie) return;
    final String? account = _sessionUsername;
    _sessionCookie = null;
    _needsWebLogin = true;
    _generation++;
    _pendingSession = null;
    try {
      await _preferenceRepository.removeSessionCookie();
    } on Exception catch (e) {
      logError('failed to remove the expired session: ${e.runtimeType}');
    }
    if (prompt && account != null && account == _sessionUsername) {
      _loginRequired.add(account);
    }
  }

  Future<String?> _requestSession({
    required String username,
    required String password,
  }) async {
    final Response<void> response = await dio.postUri<void>(
      Uri.https(authority, 'login'),
      data: LoginPostData(acct: username, pw: password, goto: 'news').toJson(),
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        connectTimeout: AppDurations.tenSeconds,
        receiveTimeout: AppDurations.tenSeconds,
        // The redirect carries Set-Cookie. Following it would hide the
        // session and force another login before the first action.
        followRedirects: false,
        validateStatus: (int? status) =>
            status == HttpStatus.found || status == HttpStatus.ok,
      ),
    );
    if (response.statusCode != HttpStatus.found) return null;
    for (final String value
        in response.headers[HttpHeaders.setCookieHeader] ?? const <String>[]) {
      final String pair = value.split(';').first;
      if (_userCookie.hasMatch(pair)) return pair;
    }
    return null;
  }

  /// Clears the in-memory session and retry history.
  ///
  /// Pending login results are ignored. The session in secure storage is
  /// left untouched.
  void _forgetSession() {
    _generation++;
    _pendingSession = null;
    _sessionUsername = null;
    _sessionCookie = null;
    _sessionRequestedAt = null;
    _needsWebLogin = false;
  }

  /// Flags [id] or removes the user's flag when [unflag] is true.
  ///
  /// Returns true only when Hacker News confirms the requested state.
  Future<bool> flag({required int id, bool unflag = false}) =>
      _itemAction(id, 'flag', undo: unflag);

  /// Vouches for a dead item so that it may be restored. Hacker News only
  /// accepts vouches from users with enough karma.
  Future<bool> vouch({required int id}) => _itemAction(id, 'vouch', how: 'up');

  Future<bool> favorite({required int id, required bool favorite}) =>
      _itemAction(id, 'fave', undo: !favorite);

  Future<bool> upvote({required int id, required bool upvote}) =>
      _itemAction(id, 'vote', how: upvote ? 'up' : 'un');

  Future<bool> downvote({required int id, required bool downvote}) =>
      _itemAction(id, 'vote', how: downvote ? 'down' : 'un');

  /// Uses the action token offered for [id], never a reply's token.
  Future<bool> _itemAction(
    int id,
    String path, {
    bool? undo,
    String? how,
  }) async {
    try {
      final Uri item = Uri.https(authority, 'item', <String, String>{
        'id': id.toString(),
      });
      final ({Document page, String cookie})? result = await readActionPage(
        item,
        this,
      );
      if (result == null || result.cookie != _sessionCookie) return false;
      final String cookie = result.cookie;
      final Options options = sessionOptions(cookie);

      ({String auth, bool undo})? readAction(Document page) {
        // The same page can contain action links for replies, each with
        // its own item ID and authorization token.
        for (final Element link in page.querySelectorAll(
          'a[href^="$path?"], a[href^="/$path?"]',
        )) {
          final Uri? uri = Uri.tryParse(link.attributes['href']!);
          if (uri == null || uri.queryParameters['id'] != id.toString()) {
            continue;
          }
          final Map<String, String> params = uri.queryParameters;
          if (path == 'vouch') {
            // Hacki only offers vouch. Never reuse an undo token, even when
            // the link has no direction and only its label identifies it.
            final String label = link.text.trim().toLowerCase();
            final List<String>? directions = uri.queryParametersAll['how'];
            if (params.containsKey('un') ||
                label.contains('unvouch') ||
                (directions == null
                    ? label != 'vouch'
                    : directions.length != 1 || directions.single != how)) {
              continue;
            }
          } else if (how != null && params['how'] != how) {
            continue;
          }
          final String? auth = params['auth'];
          if (auth == null || auth.isEmpty) continue;
          return (auth: auth, undo: params.containsKey('un'));
        }
        return null;
      }

      final ({String auth, bool undo})? current = readAction(result.page);
      if (current == null) return false;
      // Hacker News offers the inverse action once a flag or favorite is
      // set. If the link already offers undo, a repeated add is a no-op.
      if (undo != null && current.undo != undo) return true;

      final Uri action = Uri.https(authority, path, <String, String>{
        'id': id.toString(),
        'auth': current.auth,
        'how': ?how,
        if (undo ?? false) 'un': 't',
        'goto': 'item?id=$id',
      });
      final Response<String> response = await dio.getUri<String>(
        action,
        options: options,
      );
      if (await rejectedAction(response, cookie, this)) return false;
      // A redirect alone doesn't prove that Hacker News changed the flag.
      if (path == 'flag') {
        final ({Document page, String cookie})? updated = await readActionPage(
          item,
          this,
        );
        return updated != null &&
            updated.cookie == cookie &&
            readAction(updated.page)?.undo == !current.undo;
      }
      final String? location = response.headers.value(
        HttpHeaders.locationHeader,
      );
      return response.statusCode == HttpStatus.found &&
          location != null &&
          item.resolve(location).removeFragment() == item;
    } on Exception catch (e) {
      // The request URL contains the user's authorization token.
      logError('failed to update $path on $id: ${e.runtimeType}');
      return false;
    }
  }

  @override
  String get logIdentifier => 'AuthRepository';
}
