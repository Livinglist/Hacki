import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:hacki/extensions/loggable.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ChangelogRepository with Loggable {
  ChangelogRepository(this._bundle);

  final AssetBundle _bundle;

  Future<List<ChangelogEntry>> load() => _bundle.loadStructuredData(
    ChangelogEntry.assetPath,
    (String data) async => ChangelogEntry.parse(data),
  );

  /// Reuses the saved publication date for [tag] across app launches.
  Future<DateTime?> fetchPublishedAt(String tag) async {
    final String key = 'changelog.publishedAt.$tag';
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.get(key) case final String value) {
        final DateTime? cached = DateTime.tryParse(value);
        if (cached != null) return cached.toUtc();
      }
    } on Exception catch (error, stackTrace) {
      logWarning(
        'Could not read the cached release date for $tag',
        error: error,
        stackTrace: stackTrace,
      );
    }

    // A missing release may be published later, so only cache successful dates.
    final DateTime? publishedAt = await _fetchFromGitHub(tag);
    if (publishedAt == null || prefs == null) return publishedAt;
    try {
      await prefs.setString(key, publishedAt.toIso8601String());
    } on Exception catch (error, stackTrace) {
      logWarning(
        'Could not cache the release date for $tag',
        error: error,
        stackTrace: stackTrace,
      );
    }
    return publishedAt;
  }

  Future<DateTime?> _fetchFromGitHub(String tag) async {
    final Uri url = Uri.https(
      'api.github.com',
      '/repos/Livinglist/Hacki/releases/tags/',
    ).resolve(Uri.encodeComponent(tag));
    final http.Client client = http.Client();
    try {
      final http.Response response = await client
          .get(url, headers: const <String, String>{'User-Agent': 'Hacki'})
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      if (jsonDecode(response.body) case <String, dynamic>{
        'tag_name': final String name,
        'draft': false,
        'published_at': final String date,
      } when name == tag) {
        return DateTime.tryParse(date)?.toUtc();
      }
      return null;
    } on Exception catch (error, stackTrace) {
      logWarning(
        'Could not fetch the release date for $tag',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    } finally {
      client.close();
    }
  }

  /// Returns notes only for the exact [version] that was opened.
  Future<ChangelogEntry?> forVersion(String version) async {
    try {
      final List<ChangelogEntry> entries = await load();
      return entries
          .where(
            (ChangelogEntry entry) =>
                entry.version == version && entry.notes.isNotEmpty,
          )
          .firstOrNull;
    } on Object catch (error, stackTrace) {
      logError(
        'Failed to load release notes',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  @override
  String get logIdentifier => 'ChangelogRepository';
}
