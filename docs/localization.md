# Localization

Hacki follows the phone's ordered language preferences by default and falls back
to English when none are supported. Settings → Language lets you select a language
or return to System. Changes apply immediately; the selection persists with the
other preferences and resets to System when defaults are restored.

The app includes English, Spanish, French, German, Portuguese, Simplified Chinese,
Japanese, Korean, Hindi and Arabic. Arabic uses Flutter's right-to-left layout.
Hacker News posts, comments, usernames, article text and URLs remain unchanged.
iOS permission prompts are translated through `InfoPlist.strings` and follow the
iOS app language. Native companion widgets and share extensions have their own UI
and are separate from the Flutter app's language selection.

## Update translations

1. Edit `lib/l10n/app_en.arb` first, using full messages and typed placeholders.
   Use ICU plurals for counts; do not concatenate translated sentence fragments.
2. Add the message to every other `app_<language>.arb`, preserving placeholder
   names and metadata. Translations are included for every English catalog key.
3. Run `flutter gen-l10n`. The generated Dart files are ignored and are also
   generated automatically by Flutter builds (`flutter.generate: true`).
4. Run `flutter test test/l10n test/models/localization_test.dart` to check catalog
   completeness, locale selection, persistence, live switching, RTL and dates.

Widgets use `context.l10n` to register a dependency on the active locale. Models,
notifications and code without a build context use `L10n.current`; avoid storing
translated strings in fields or caches. Register a localization dependency in
widgets that only display model labels. Date caches must include the locale.
The background reply fetcher restores the saved language before notifying.

For a new language, add its ARB catalog, native name in `L10n.languageNames`, iOS
`CFBundleLocalizations` entry, and localized permission resources to the Xcode
project. Flutter supplies Material, Cupertino and Widgets translations through the
app's localization delegates.
