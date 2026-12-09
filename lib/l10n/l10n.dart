import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hacki/l10n/app_localizations.dart';

export 'package:hacki/l10n/app_localizations.dart';

part 'string_translations.g.dart';

/// Localization for models, notifications and code without a context.
/// Widgets call [watch] once per build to rebuild on locale changes.
abstract final class L10n {
  /// An empty string follows the device's ordered language preferences.
  static String _languageCode = '';
  static AppLocalizations? _active;

  static String get languageCode => _languageCode;

  static set languageCode(String value) {
    if (_languageCode == value) return;
    _languageCode = value;
    _active = null;
  }

  /// Synchronizes context-free lookups with Flutter's resolved app locale.
  static List<LocalizationsDelegate<dynamic>> get localizationsDelegates =>
      <LocalizationsDelegate<dynamic>>[
        _I18nDelegate(languageCode),
        ...AppLocalizations.localizationsDelegates.where(
          (LocalizationsDelegate<dynamic> delegate) =>
              delegate.type != AppLocalizations,
        ),
      ];

  /// Register once in each widget or dialog builder that displays translations.
  static void watch(BuildContext context) {
    Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  @visibleForTesting
  static void reset() {
    _languageCode = '';
    _active = null;
  }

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

  static AppLocalizations get current =>
      _active ??
      lookupAppLocalizations(
        resolveLocale(PlatformDispatcher.instance.locales),
      );
}

extension LocalizationContext on BuildContext {
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      L10n.current;
}

/// Translates the original English string without requiring a BuildContext.
/// Unknown strings return themselves. Messages with arguments use generated
/// methods.
extension StringI18n on String {
  String get i18n => _translateString(this, L10n.current);
}

class _I18nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _I18nDelegate(this.languageCode);

  final String languageCode;

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.delegate.isSupported(locale);

  @override
  Future<AppLocalizations> load(Locale locale) {
    final AppLocalizations messages = lookupAppLocalizations(locale);
    L10n._active = messages;
    return SynchronousFuture<AppLocalizations>(messages);
  }

  @override
  bool shouldReload(_I18nDelegate old) => languageCode != old.languageCode;
}
