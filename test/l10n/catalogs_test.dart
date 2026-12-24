import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/l10n/message_formatter.dart';
import 'package:hacki/models/changelog_entry.dart';

void main() {
  final Map<String, String> english = _catalog('en');

  test('catalogs include published and upcoming notes for both platforms', () {
    final String history = File(ChangelogEntry.assetPath).readAsStringSync();
    for (final ChangelogEntry entry in ChangelogEntry.parse(history)) {
      for (final ChangelogLine line in entry.noteLines(
        includeAndroid: true,
        includeIos: true,
      )) {
        if (line.text.isEmpty) continue;
        expect(english, contains(line.text), reason: entry.tag);
      }
    }
  });

  test('every catalog is advertised as a supported language', () {
    final Set<String> files = Directory('lib/l10n/translations')
        .listSync()
        .whereType<File>()
        .where((File file) => file.path.endsWith('.json'))
        .map((File file) => file.uri.pathSegments.last.split('.').first)
        .toSet();
    expect(files, L10n.languageNames.keys.toSet());
    expect(
      L10n.supportedLocales.map(L10n.languageCodeForLocale).toSet(),
      files,
    );
  });

  test('English catalogs are keyed by their exact original strings', () {
    expect(english, isNotEmpty);
    for (final MapEntry<String, String> entry in english.entries) {
      expect(entry.key, entry.value);
      expect(entry.key, isNotEmpty);
    }
    expect(english, contains('Language'));
    expect(english, contains('Cancel'));
    expect(english, isNot(contains('settingsLanguage')));
  });

  for (final String language in L10n.languageNames.keys) {
    test('$language contains every source and preserves message arguments', () {
      final Map<String, String> translations = _catalog(language);
      expect(translations.keys.toSet(), english.keys.toSet());
      for (final String source in english.keys) {
        final String translated = translations[source]!;
        expect(translated.trim(), isNotEmpty, reason: '$language:$source');
        expect(
          MessageFormatter.validate(translated),
          MessageFormatter.validate(source),
          reason: '$language:$source',
        );
      }
    });
  }

  for (final String language in L10n.languageNames.keys) {
    test(
      '$language formats all catalog templates across plural categories',
      () {
        for (final String translated in _catalog(language).values) {
          final Set<String> arguments = MessageFormatter.validate(translated);
          if (arguments.isEmpty) continue;
          for (final int count in <int>[0, 1, 2, 3, 5, 11, 100]) {
            final Map<String, Object> values = <String, Object>{
              for (final String name in arguments) name: count,
            };
            final String rendered = MessageFormatter.format(
              translated,
              values,
              locale: language,
            );
            expect(rendered, isNotEmpty);
            expect(rendered, isNot(contains('{')), reason: translated);
            expect(rendered, isNot(contains('}')), reason: translated);
          }
        }
      },
    );
  }

  test('compiled catalogs equal authoritative JSON translation catalogs', () {
    // Exercise public lookups rather than importing the generated part.
    addTearDown(L10n.reset);
    for (final String language in L10n.languageNames.keys) {
      L10n.languageCode = language;
      for (final MapEntry<String, String> entry in _catalog(language).entries) {
        expect(entry.key.i18n, entry.value, reason: '$language:${entry.key}');
      }
    }
  });
}

Map<String, String> _catalog(String language) =>
    (jsonDecode(File('lib/l10n/translations/$language.json').readAsStringSync())
            as Map<String, dynamic>)
        .cast<String, String>();
