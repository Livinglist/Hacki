import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:hacki/l10n/app_localizations.dart';

export 'package:hacki/l10n/app_localizations.dart';

/// Localization for models, notifications and code without a context.
/// Widgets should use [LocalizationContext.l10n] to rebuild on locale changes.
abstract final class L10n {
  /// An empty string follows the device's ordered language preferences.
  static String languageCode = '';

  static const Map<String, String> languageNames = <String, String>{
    'en': 'English',
    'es': 'Español',
    'fr': 'Français',
    'de': 'Deutsch',
    'pt': 'Português',
    'zh': '简体中文',
    'ja': '日本語',
    'ko': '한국어',
    'hi': 'हिन्दी',
    'ar': 'العربية',
  };

  static Locale? localeForLanguageCode(String code) =>
      languageNames.containsKey(code) ? Locale(code) : null;

  static Locale resolveLocale(List<Locale> deviceLocales, {String? override}) {
    return localeForLanguageCode(override ?? languageCode) ??
        basicLocaleListResolution(
          deviceLocales,
          AppLocalizations.supportedLocales,
        );
  }

  static AppLocalizations get current => lookupAppLocalizations(
    resolveLocale(PlatformDispatcher.instance.locales),
  );
}

extension LocalizationContext on BuildContext {
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      L10n.current;
}
