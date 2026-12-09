import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hacki/l10n/message_formatter.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

export 'package:hacki/l10n/locale_listener.dart';

part 'catalogs.g.dart';

/// Resolves the single app language for widgets, models and notifications.
abstract final class L10n {
  static String _languageCode = '';
  static I18nMessages? _active;

  /// An empty string follows the device's ordered language preferences.
  static String get languageCode => _languageCode;

  static set languageCode(String value) {
    if (_languageCode == value) return;
    _languageCode = value;
    _active = null;
  }

  static const Map<String, String> languageNames = <String, String>{
    'en': 'English',
    'es': 'Español',
    'fr': 'Français',
    'de': 'Deutsch',
    'pt': 'Português',
    'zh': '简体中文',
    'zh_TW': '繁體中文',
    'ja': '日本語',
    'ko': '한국어',
    'hi': 'हिन्दी',
  };

  static final List<Locale> supportedLocales = List<Locale>.unmodifiable(
    languageNames.keys.map((String code) => localeForLanguageCode(code)!),
  );

  static List<LocalizationsDelegate<dynamic>> get localizationsDelegates =>
      <LocalizationsDelegate<dynamic>>[
        _I18nDelegate(languageCode),
        ...GlobalMaterialLocalizations.delegates,
      ];

  @visibleForTesting
  static void reset() {
    _languageCode = '';
    _active = null;
  }

  static Locale? localeForLanguageCode(String code) {
    if (!languageNames.containsKey(code)) return null;
    final List<String> parts = code.split('_');
    return Locale(parts.first, parts.length > 1 ? parts[1] : null);
  }

  /// The full catalog/persistence code, including Chinese writing variants.
  static String languageCodeForLocale(Locale locale) {
    if (locale.languageCode != 'zh') return locale.languageCode;
    // A requested writing system takes precedence over the device's region.
    if (locale.scriptCode == 'Hant') return 'zh_TW';
    if (locale.scriptCode == 'Hans') return 'zh';
    return switch (locale.countryCode) {
      'TW' || 'HK' || 'MO' => 'zh_TW',
      _ => 'zh',
    };
  }

  static Locale resolveLocale(List<Locale> deviceLocales, {String? override}) =>
      localeForLanguageCode(override ?? languageCode) ??
      basicLocaleListResolution(
        deviceLocales.map((Locale locale) {
          if (locale.languageCode != 'zh') return locale;
          return localeForLanguageCode(languageCodeForLocale(locale))!;
        }).toList(),
        supportedLocales,
      );

  /// Use the same script-aware resolution in Flutter and background lookups.
  static Locale localeListResolutionCallback(
    List<Locale>? deviceLocales,
    Iterable<Locale> supported,
  ) => resolveLocale(
    deviceLocales ?? const <Locale>[],
    // Flutter caches device resolution separately from MaterialApp.locale.
    // Applying the app override here would leave that cache stale on System.
    override: '',
  );

  static I18nMessages get current =>
      _active ??
      I18nMessages(
        languageCodeForLocale(
          resolveLocale(PlatformDispatcher.instance.locales),
        ),
      );
}

/// Looks up exact original English strings in one language's catalog.
class I18nMessages {
  const I18nMessages(this.localeName);

  final String localeName;

  Map<String, String> get _catalog =>
      translationCatalogs[localeName] ?? translationCatalogs['en']!;

  String translate(String source) => _catalog[source] ?? source;

  String format(String source, Map<String, Object> arguments) {
    final String? translated = _catalog[source];
    return MessageFormatter.format(
      translated ?? source,
      arguments,
      locale: translated == null ? 'en' : localeName,
    );
  }
}

/// Original English text is the key. No context or generated IDs are required.
extension StringI18n on String {
  String get i18n => L10n.current.translate(this);

  String i18nWith(Map<String, Object> arguments) =>
      L10n.current.format(this, arguments);
}

class _I18nDelegate extends LocalizationsDelegate<I18nMessages> {
  const _I18nDelegate(this.languageCode);

  final String languageCode;

  @override
  bool isSupported(Locale locale) =>
      L10n.languageNames.containsKey(L10n.languageCodeForLocale(locale));

  @override
  Future<I18nMessages> load(Locale locale) {
    final I18nMessages messages = I18nMessages(
      L10n.languageCodeForLocale(locale),
    );
    L10n._active = messages;
    return SynchronousFuture<I18nMessages>(messages);
  }

  @override
  bool shouldReload(_I18nDelegate old) => languageCode != old.languageCode;
}
