# Localization

Hacki follows the phone's preferred languages by default, with English as the
fallback. Settings → Language selects a language or restores System mode. Changes
apply immediately, persist across launches, and reset to System with defaults.

The app includes English, Spanish, French, German, Portuguese, Simplified Chinese,
Japanese, Korean, Hindi and Arabic. Arabic uses right-to-left layout. Hacker News
posts, comments, usernames, articles and URLs retain their original content.
iOS permission prompts use localized `InfoPlist.strings` and follow the iOS app
language. Native companion widgets and share extensions have separate UI.

## Original strings are the keys

```dart
import 'package:hacki/l10n/l10n.dart';

Text('Language'.i18n)
Text('Replying to {author}'.i18nWith(<String, Object>{'author': username}))
```

The context-free getter uses the original English text. The same exact text is
the key in every JSON catalog under `lib/l10n/translations/`. There are no symbolic
message IDs or ARB files. Unknown text falls back to itself. Keys preserve spaces,
punctuation and newlines. Identical English text shares a single translation.

Parameterized messages use named values and full ICU plural templates with
`.i18nWith`. Values such as usernames are inserted after lookup and remain
unchanged. The formatter supports named placeholders and cardinal plurals with
exact-number selectors and CLDR categories; apostrophes are literal. Other ICU
formats are rejected. Use `intl` for locale-aware dates and numbers.

Widgets and dialog builders call `L10n.watch(context)` once per build. Individual
translation calls need no context. `L10n.localizationsDelegates` synchronizes the
active app language and provides Flutter's built-in UI translations. Language
changes preserve navigation, open dialogs and form state. Do not store translated
results in fields or `initState`; keep the original string and translate at use.
The background reply fetcher restores the saved language before notifying.

## Update translations

1. Add the exact original message to `en.json`, with the same text as its value.
2. Add its translation to the other nine JSON files using that original key.
   Preserve placeholder names and use plural forms appropriate to each language.
3. Run `dart tool/generate_i18n.dart` and commit `lib/l10n/catalogs.g.dart` alongside
   the JSON files. The generated catalog makes lookups synchronous in both UI and
   background code; it does not require asset loading or Flutter code generation.
4. Run `flutter test test/l10n test/models/localization_test.dart` for catalog,
   formatting, persistence, language switching, RTL and date checks.

For a new language, add its JSON catalog, native name in `L10n.languageNames`, iOS
`CFBundleLocalizations` entry and localized permission resources in Xcode. Keep
locale-sensitive caches keyed by language. The active language is app-wide.
