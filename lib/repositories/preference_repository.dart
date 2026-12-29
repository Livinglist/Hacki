import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/network_proxy.dart';
import 'package:hacki/models/preference.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synced_shared_preferences/synced_shared_preferences.dart';

/// [PreferenceRepository] is for storing user preferences.
class PreferenceRepository with Loggable {
  PreferenceRepository({
    SyncedSharedPreferences? syncedPrefs,
    Future<SharedPreferences>? prefs,
    FlutterSecureStorage? secureStorage,
  }) : _syncedPrefs = syncedPrefs ?? SyncedSharedPreferences.instance,
       _prefs = prefs ?? SharedPreferences.getInstance(),
       _secureStorage = secureStorage ?? const FlutterSecureStorage();

  /// Identifies the active account after its credentials have been saved.
  static const String _usernameKey = 'username';

  /// Holds the password from native login, if the user supplied one.
  static const String _passwordKey = 'password';

  /// Stores the cookie with its owner's username to prevent cross-account use.
  static const String _sessionKey = 'session';

  static const String _blocklistKey = 'blocklist';
  static const String _filterKeywordsKey = 'filterKeywords';
  static const String _filterDomainsKey = 'filterDomains';
  static const String _pinnedItemsIdsKey = 'pinnedStoriesIds';
  static const String _unreadCommentsIdsKey = 'unreadCommentsIds';
  static const String _lastReadStoryIdKey = 'lastReadStoryId';
  static const String _downloadTimestampKey = 'downloadTimestamp';
  static const String _openedVersionsKey = 'openedVersions';
  static const String _tourKey = 'tour';
  static const String _proxyEnabledKey = 'proxyEnabled';
  static const String _proxyHostKey = 'proxyHost';
  static const String _proxyPortKey = 'proxyPort';

  final SyncedSharedPreferences _syncedPrefs;
  final Future<SharedPreferences> _prefs;
  final FlutterSecureStorage _secureStorage;

  /// Selects the first language without changing an existing saved choice.
  ///
  /// Older versions write the tour marker on the first home screen and may
  /// retain other app preferences. Read this before current startup writes
  /// defaults, then persist even System mode so later launches are unambiguous.
  Future<String> initializeLanguagePreference({
    required String preferenceKey,
  }) async {
    final SharedPreferences prefs = await _prefs;
    final String? saved = prefs.getString(preferenceKey);
    if (saved != null) return saved;

    final String initialLanguage = prefs.getKeys().isEmpty ? '' : 'en';
    await prefs.setString(preferenceKey, initialLanguage);
    return initialLanguage;
  }

  /// Restores the home and available tab order for the first frame.
  ///
  /// A saved `tabNames` string takes precedence over the 3.8.2 `tabOrder`
  /// integer. Even an empty string selects the defaults, so resetting the
  /// tabs cannot bring back an older layout on the next launch.
  ///
  /// If only the integer is available, [TabOrderPreference.fromLegacy]
  /// restores the original five feeds in their saved order. If saving the
  /// names fails, the restored order still applies to this launch.
  Future<TabOrderPreference> initializeTabOrderPreference() async {
    const TabOrderPreference defaults = TabOrderPreference();
    final SharedPreferences prefs = await _prefs;
    final Object? saved = prefs.get(defaults.key);
    if (saved is String) return TabOrderPreference(val: saved);

    final Object? legacy = prefs.get(TabOrderPreference.legacyKey);
    if (legacy is! int) return defaults;

    final TabOrderPreference order = TabOrderPreference.fromLegacy(legacy);
    try {
      await prefs.setString(order.key, order.val);
    } on Object catch (error, stackTrace) {
      // Use the restored tabs even if saving the new format has to wait.
      logWarning(
        'Failed to save the tab order',
        error: error,
        stackTrace: stackTrace,
      );
    }
    return order;
  }

  /// Whether this device remembers an account, even without a saved cookie.
  Future<bool> get loggedIn async => await username != null;

  /// The active account in secure storage, or null while signed out.
  Future<String?> get username async => _secureStorage.read(key: _usernameKey);

  /// The native login password available for session renewal, if any.
  Future<String?> get password async => _secureStorage.read(key: _passwordKey);

  Future<bool?> getBool(String key) =>
      _prefs.then((SharedPreferences prefs) => prefs.getBool(key));

  Future<int?> getInt(String key) =>
      _prefs.then((SharedPreferences prefs) => prefs.getInt(key));

  Future<double?> getDouble(String key) =>
      _prefs.then((SharedPreferences prefs) => prefs.getDouble(key));

  Future<String?> getString(String key) =>
      _prefs.then((SharedPreferences prefs) => prefs.getString(key));

  void setString(String key, String val) =>
      _prefs.then((SharedPreferences prefs) => prefs.setString(key, val));

  //ignore: avoid_positional_boolean_parameters
  void setBool(String key, bool val) =>
      _prefs.then((SharedPreferences prefs) => prefs.setBool(key, val));

  void setInt(String key, int val) =>
      _prefs.then((SharedPreferences prefs) => prefs.setInt(key, val));

  void setDouble(String key, double val) =>
      _prefs.then((SharedPreferences prefs) => prefs.setDouble(key, val));

  /// Records this launch and returns the version whose notes are due, if any.
  Future<String?> recordAppLaunch() async {
    try {
      final String version = (await PackageInfo.fromPlatform()).version;
      if (version.isEmpty) return null;

      final SharedPreferences prefs = await _prefs;
      final List<String>? opened = prefs.getStringList(_openedVersionsKey);
      if (opened?.contains(version) ?? false) return null;

      // Resetting the dialog may leave an empty list on a returning install.
      // Older installs recorded the tour prompt, even if the user declined it.
      final bool returning = opened != null || prefs.containsKey(_tourKey);
      await prefs.setStringList(_openedVersionsKey, <String>[
        ...?opened,
        version,
      ]);
      return returning ? version : null;
    } on Object catch (error, stackTrace) {
      logError(
        'Failed to record app launch',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> resetChangelogDialog() async {
    try {
      final String version = (await PackageInfo.fromPlatform()).version;
      final SharedPreferences prefs = await _prefs;
      final List<String>? opened = prefs.getStringList(_openedVersionsKey);
      if (opened != null && opened.remove(version)) {
        await prefs.setStringList(_openedVersionsKey, opened);
      }
    } on Object catch (error, stackTrace) {
      logError(
        'Failed to reset the changelog dialog',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<bool?> get hasSeenTour => getBool(_tourKey);

  void markTourAsCompleted() => setBool(_tourKey, true);

  void resetTourStatus() => setBool(_tourKey, false);

  Future<bool> hasPushed(int commentId) async =>
      _prefs.then((SharedPreferences prefs) {
        final bool? val = prefs.getBool(_getPushNotificationKey(commentId));

        if (val == null) return false;

        return true;
      });

  Future<int?> getDownloadTimestamp() async {
    return _prefs.then(
      (SharedPreferences prefs) => prefs.getInt(_downloadTimestampKey),
    );
  }

  Future<void> setDownloadTimestamp({required int timestamp}) async {
    return _prefs.then((SharedPreferences prefs) async {
      await prefs.setInt(_downloadTimestampKey, timestamp);
    });
  }

  Future<void> removeDownloadTimestamp() async {
    return _prefs.then((SharedPreferences prefs) async {
      await prefs.remove(_downloadTimestampKey);
    });
  }

  /// Saves the session and, for native logins, the password used to renew it.
  ///
  /// Web reauthentication for the same [username] updates only the cookie.
  /// When switching accounts, writing a null [password] to secure storage
  /// deletes the previous account's password.
  Future<void> setAuth({
    required String username,
    required String cookie,
    String? password,
  }) async {
    if (password == null && await this.username == username) {
      return setSessionCookie(username: username, cookie: cookie);
    }

    // Publish the username last so an interrupted account switch cannot pair
    // one user's password with another user's name.
    await _secureStorage.delete(key: _usernameKey);
    try {
      await setSessionCookie(username: username, cookie: cookie);
      await _secureStorage.write(
        key: _passwordKey,
        value: password,
        aOptions: AndroidOptions.defaultOptions,
      );
      await _secureStorage.write(
        key: _usernameKey,
        value: username,
        aOptions: AndroidOptions.defaultOptions,
      );
    } on Exception {
      await removeAuth();
      rethrow;
    }
  }

  /// Clears the account and credentials while retaining per-user preferences.
  Future<void> removeAuth() async {
    await _secureStorage.delete(key: _usernameKey);
    await _secureStorage.delete(key: _passwordKey);
    await removeSessionCookie();
  }

  /// The Hacker News session saved for [username], if any.
  ///
  /// Secure storage keeps the cookie across launches so Hacki can reuse it
  /// without reading the password. Returns null for invalid JSON, a missing
  /// or empty cookie, or a session belonging to another account.
  Future<String?> sessionCookie({required String username}) async {
    final String? saved = await _secureStorage.read(key: _sessionKey);
    if (saved == null) return null;

    try {
      final Object? session = jsonDecode(saved);
      if (session is Map<String, dynamic> && session['username'] == username) {
        final Object? cookie = session['cookie'];
        if (cookie is String && cookie.isNotEmpty) return cookie;
      }
    } on FormatException {
      // Treated as no session.
    }
    return null;
  }

  /// Replaces the cookie for [username] without touching the saved password.
  Future<void> setSessionCookie({
    required String username,
    required String cookie,
  }) => _secureStorage.write(
    key: _sessionKey,
    value: jsonEncode(<String, String>{'username': username, 'cookie': cookie}),
    aOptions: AndroidOptions.defaultOptions,
  );

  /// Drops a rejected session while keeping the account available for login.
  Future<void> removeSessionCookie() => _secureStorage.delete(key: _sessionKey);

  //#region fav

  Future<List<int>> favList({required String of}) async {
    final SharedPreferences prefs = await _prefs;
    if (Platform.isIOS) {
      final List<String> previousList =
          ((prefs.getStringList(_getFavKey('')) ?? <String>[])
                ..addAll(prefs.getStringList(_getFavKey(of)) ?? <String>[]))
              .toList();

      /// Since v0.2.5, fav list will be stored in [NSUbiquitousKeyValueStore]
      /// instead of [UserDefaults] on iOS.
      if (previousList.isNotEmpty) {
        for (final String fav in previousList) {
          await addFav(username: of, id: int.parse(fav));
        }

        await prefs.remove(_getFavKey(''));
        await prefs.remove(_getFavKey(of));
      }

      final List<String>? initialList = await _syncedPrefs.getStringList(
        key: _getFavKey(''),
      );
      final List<String>? userList = await _syncedPrefs.getStringList(
        key: _getFavKey(of),
      );

      return <String>{...?initialList, ...?userList}.map(int.parse).toList();
    } else {
      final List<int> favList =
          ((prefs.getStringList(_getFavKey('')) ?? <String>[])
                ..addAll(prefs.getStringList(_getFavKey(of)) ?? <String>[]))
              .map(int.parse)
              .toList();

      return favList;
    }
  }

  Future<void> addFav({required String username, required int id}) async {
    final String key = _getFavKey(username);

    if (Platform.isIOS) {
      final List<String> favListInString =
          (await _syncedPrefs.getStringList(key: key)) ?? <String>[];
      final List<int> favList = favListInString.map(int.parse).toList()
        ..insert(0, id);

      await _syncedPrefs.setStringList(
        key: key,
        val: favList.map((int e) => e.toString()).toList(),
      );
    } else {
      final SharedPreferences prefs = await _prefs;
      final List<String> favListInString =
          prefs.getStringList(key) ?? <String>[];
      final List<int> favList = favListInString.map(int.parse).toList()
        ..insert(0, id);

      await prefs.setStringList(
        key,
        favList.map((int e) => e.toString()).toList(),
      );
    }
  }

  Future<void> overwriteFav({
    required String username,
    required Iterable<int> ids,
  }) async {
    final String key = _getFavKey(username);
    final List<String> favList = ids
        .map((int e) => e.toString())
        .toList(growable: false);

    if (Platform.isIOS) {
      await _syncedPrefs.setStringList(key: key, val: favList);
    } else {
      final SharedPreferences prefs = await _prefs;

      await prefs.setStringList(key, favList);
    }
  }

  Future<void> removeFav({required String username, required int id}) async {
    final String key = _getFavKey(username);

    if (Platform.isIOS) {
      final List<String> favListInString =
          (await _syncedPrefs.getStringList(key: key)) ?? <String>[];
      final List<int> favList = favListInString.map(int.parse).toList()
        ..remove(id);
      await _syncedPrefs.setStringList(
        key: key,
        val: favList.map((int e) => e.toString()).toList(),
      );
    } else {
      final SharedPreferences prefs = await _prefs;
      final List<String> favListInString =
          prefs.getStringList(key) ?? <String>[];
      final List<int> favList = favListInString.map(int.parse).toList()
        ..remove(id);
      await prefs.setStringList(
        key,
        favList.map((int e) => e.toString()).toList(),
      );
    }
  }

  Future<void> clearAllFavs({required String username}) async {
    final String key = _getFavKey(username);

    if (Platform.isIOS) {
      await _syncedPrefs.setStringList(key: key, val: <String>[]);
    } else {
      final SharedPreferences prefs = await _prefs;
      await prefs.setStringList(key, <String>[]);
    }
  }

  static String _getFavKey(String username) => 'fav_$username';

  //#endregion

  //#region vote

  Future<bool?> vote({required int submittedTo, required String from}) async {
    final SharedPreferences prefs = await _prefs;
    final String key = _getVoteKey(from, submittedTo);
    final bool? vote = prefs.getBool(key);
    return vote;
  }

  Future<void> addVote({
    required String username,
    required int id,
    required bool vote,
  }) async {
    final SharedPreferences prefs = await _prefs;
    final String key = _getVoteKey(username, id);
    await prefs.setBool(key, vote);
  }

  Future<void> removeVote({required String username, required int id}) async {
    final SharedPreferences prefs = await _prefs;
    final String key = _getVoteKey(username, id);
    await prefs.remove(key);
  }

  String _getVoteKey(String username, int id) => 'vote_$username-$id';

  //#endregion

  static String _getFlagsKey(String username) => 'flags_$username';

  /// The account-specific key for vouches, which survive logout like flags.
  static String _getVouchesKey(String username) => 'vouches_$username';

  /// Items [username] has flagged through Hacki on this device.
  Future<Set<int>> flaggedItemIds(String username) =>
      _itemIds(_getFlagsKey(username));

  /// Replaces the saved flags for [username] with [ids] after a flag or undo.
  Future<void> updateFlaggedItemIds(String username, Set<int> ids) =>
      _updateItemIds(_getFlagsKey(username), ids);

  /// Vouches for [username] recorded in Hacki or found on signed-in threads.
  ///
  /// A restored item can still offer the option to undo a vouch.
  Future<Set<int>> vouchedItemIds(String username) =>
      _itemIds(_getVouchesKey(username));

  /// Replaces the saved vouches for [username] with the complete set of [ids].
  Future<void> updateVouchedItemIds(String username, Set<int> ids) =>
      _updateItemIds(_getVouchesKey(username), ids);

  /// The distinct item IDs under [key], ignoring entries that fail to parse.
  Future<Set<int>> _itemIds(String key) async {
    final SharedPreferences prefs = await _prefs;
    final List<String> ids = prefs.getStringList(key) ?? const <String>[];
    return ids.map(int.tryParse).whereType<int>().toSet();
  }

  /// Stores [ids] as strings to preserve the existing flag list format.
  Future<void> _updateItemIds(String key, Set<int> ids) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setStringList(key, ids.map((int id) => id.toString()).toList());
  }

  //#region blocklist

  Future<List<String>> get blocklist async => _prefs.then(
    (SharedPreferences prefs) =>
        prefs.getStringList(_blocklistKey) ?? <String>[],
  );

  Future<void> updateBlocklist(List<String> usernames) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setStringList(_blocklistKey, usernames);
  }

  //#endregion

  //#region filter

  Future<List<String>> get filterKeywords async => _prefs.then(
    (SharedPreferences prefs) =>
        prefs.getStringList(_filterKeywordsKey) ?? <String>[],
  );

  Future<void> updateFilterKeywords(List<String> keywords) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setStringList(_filterKeywordsKey, keywords);
  }

  Future<List<String>> get filterDomains async => _prefs.then(
    (SharedPreferences prefs) =>
        prefs.getStringList(_filterDomainsKey) ?? <String>[],
  );

  Future<void> updateFilterDomains(List<String> domains) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setStringList(_filterDomainsKey, domains);
  }

  //#endregion

  //#region pins

  Future<List<int>> get pinnedItemsIds async {
    if (Platform.isIOS) {
      final List<String>? favList = await _syncedPrefs.getStringList(
        key: _pinnedItemsIdsKey,
      );
      return favList?.map(int.parse).toList() ?? <int>[];
    } else {
      return _prefs.then(
        (SharedPreferences prefs) =>
            prefs.getStringList(_pinnedItemsIdsKey)?.map(int.parse).toList() ??
            <int>[],
      );
    }
  }

  Future<void> updatePinnedItemsIds(List<int> ids) async {
    if (Platform.isIOS) {
      await _syncedPrefs.setStringList(
        key: _pinnedItemsIdsKey,
        val: ids.map((int e) => e.toString()).toList(),
      );
    } else {
      final SharedPreferences prefs = await _prefs;
      await prefs.setStringList(
        _pinnedItemsIdsKey,
        ids.map((int e) => e.toString()).toList(),
      );
    }
  }

  //#endregion

  //#region unread comment ids

  Future<List<int>> get unreadCommentsIds async => _prefs.then(
    (SharedPreferences prefs) =>
        prefs.getStringList(_unreadCommentsIdsKey)?.map(int.parse).toList() ??
        <int>[],
  );

  Future<void> updateUnreadCommentsIds(List<int> ids) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setStringList(
      _unreadCommentsIdsKey,
      ids.map((int e) => e.toString()).toList(),
    );
  }

  //#endregion

  //#region reminder

  Future<int?> get lastReadStoryId async =>
      _prefs.then((SharedPreferences prefs) {
        final String? val = prefs.getString(_lastReadStoryIdKey);

        if (val == null) return null;

        return int.tryParse(val);
      });

  Future<void> updateLastReadStoryId(int? id) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setString(_lastReadStoryIdKey, id.toString());
  }

  //#endregion

  //#region proxy

  /// The proxy as it is stored right now. The values are read again from
  /// disk because the background isolate would otherwise keep using the
  /// ones it saw first.
  Future<NetworkProxy> get networkProxy async {
    final SharedPreferences prefs = await _prefs;
    await prefs.reload();
    return NetworkProxy(
      isEnabled: prefs.getBool(_proxyEnabledKey) ?? false,
      host: prefs.getString(_proxyHostKey) ?? '',
      port: prefs.getInt(_proxyPortKey),
    );
  }

  Future<void> updateNetworkProxy(NetworkProxy proxy) async {
    final SharedPreferences prefs = await _prefs;
    final int? port = proxy.port;
    await prefs.setBool(_proxyEnabledKey, proxy.isEnabled);
    await prefs.setString(_proxyHostKey, proxy.host);
    if (port == null) {
      await prefs.remove(_proxyPortKey);
    } else {
      await prefs.setInt(_proxyPortKey, port);
    }
  }

  //#endregion

  Future<void> updateHasPushed(int commentId) async {
    final SharedPreferences prefs = await _prefs;
    await prefs.setBool(_getPushNotificationKey(commentId), true);
  }

  static String _getPushNotificationKey(int commentId) => 'pushed_$commentId';

  @override
  String get logIdentifier => 'PreferenceRepository';
}
