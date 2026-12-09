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
3. Run `flutter gen-l10n` and `dart tool/generate_i18n.dart`. Flutter generates
   `app_localizations*.dart` automatically during builds; those files are ignored.
   Commit the generated String lookup in `string_translations.g.dart`.
4. Run `flutter test test/l10n test/models/localization_test.dart` to check catalog
   completeness, locale selection, persistence, live switching, RTL and dates.

Fixed messages use a context-free String getter:

```dart
import 'package:hacki/l10n/l10n.dart';

Text('Language'.i18n)
```

The extension is also exported by `extensions/string_extension.dart`. Keys are the
exact original English strings, including punctuation, spaces and newlines.
Unknown text falls back to the original string. A stored English string resolves
the current translation whenever `.i18n` is read; avoid caching the
translated result in fields or `initState`. Identical original text shares one
translation per language; the generator rejects conflicting duplicate entries.
ARB identifiers are internal to Flutter’s generated implementation and are not
accepted as String lookup keys.

Widgets and dialog builders call `L10n.watch(context)` once per build to observe
language changes. Individual `.i18n` calls need no context. The app registers
`L10n.localizationsDelegates` to synchronize these lookups with Flutter's resolved
locale, including device-language changes. This keeps routes and form state intact.
The active language is app-wide, so nested apps with different locales should use
the generated context-specific API instead.

Messages with placeholders or ICU plurals retain generated methods, for example
`L10n.current.modelMinutesAgo(count)`, so plural selection and argument types remain
correct. Date caches include the locale. The background reply fetcher restores the
saved language before notifying and can translate without a widget tree.

For a new language, add its ARB catalog, native name in `L10n.languageNames`, iOS
`CFBundleLocalizations` entry, and localized permission resources to the Xcode
project. Flutter supplies Material, Cupertino and Widgets translations through the
app's localization delegates.
