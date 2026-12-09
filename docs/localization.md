# Localization

Fresh installs follow the phone's preferred languages, with English as the
fallback. Installs opened before this update start in English, detected from
existing on-device app preferences. A one-time migration saves that initial choice
and preserves any language already selected, including System mode. Settings →
Language, directly below Theme, selects a language or restores System mode. Changes
apply immediately, persist across launches, and reset to System with defaults.

The app includes English, Spanish, French, German, Portuguese, Simplified Chinese,
Traditional Chinese, Japanese, Korean and Hindi. Traditional Chinese uses
the `zh_TW` catalog and saved choice. System mode recognizes `zh-Hant` and Chinese
locales in Taiwan, Hong Kong and Macau; explicit `zh-Hans` uses Simplified Chinese.
Unsupported phone languages, including Arabic, fall back to English. Hacker News
posts, comments, usernames, articles and URLs retain their original content.
The random About tile phrases and the Eye Candy subtitle retain their original
text and languages; the item-screen tips are translated.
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

`LocaleListener` is installed once in `MaterialApp.builder`, above the app router
and its overlays. It observes the resolved locale and refreshes existing elements
when that locale changes, including const widgets and open dialogs. Widgets need
no translation subscription or context at individual call sites. Navigation,
controllers, scroll positions and form state stay mounted.

`L10n.localizationsDelegates` synchronizes the active app language and supplies
Flutter's built-in UI translations. Do not store translated results in fields or
`initState`; keep the original string and translate at use. The background reply
fetcher restores the saved language before notifying.

## Update translations

1. Use the original English string with `.i18n` or `.i18nWith` in app code.
   The push workflow extracts changes and generates missing translations.
2. To sync before pushing, run `dart run tool/sync_i18n.dart --all` with
   `TRANSLATION_API_KEY` set. Existing translations are preserved; they can also
   be reviewed and edited directly in the JSON catalogs.
3. After manual catalog edits, run `dart tool/generate_i18n.dart` and commit the
   JSON and generated catalog. Use `--check` to verify generation without writes.
4. Run `flutter test test/l10n test/tool test/models/localization_test.dart` for
   catalog, automation, formatting, persistence, language and date checks.

For a new language, add its JSON catalog, native name in `L10n.languageNames`, iOS
`CFBundleLocalizations` entry and localized permission resources in Xcode. Keep
locale-sensitive caches keyed by language. The active language is app-wide.

## Automatic synchronization in GitHub Actions

The **Sync translations** workflow runs on every branch push. It parses Dart files
changed since the last successfully indexed source revision, including changes
from an earlier canceled or failed run. The push's before/after range also detects
manual edits to the generated index and triggers a full audit when necessary. The
committed index keeps track of unchanged files too, so removing or renaming one
use never removes a message that another app file still uses. New branches and
manual workflow runs perform a full audit. Extractor changes, older index schemas
and unavailable indexed commits also trigger a full audit. Existing translations
are preserved; newly missing translations are generated with OpenAI, obsolete keys
are removed, and the compiled catalog is regenerated.

Both incremental and full scans preserve the saved revision when the per-file
string index is unchanged, avoiding revision-only bot commits. This includes
squash merges that remove the saved revision from checkout history: later scans
safely use full audits until a real index change records a new revision. Changes
in string ownership still update the index even when all translations exist.
Missing or invalid indexes are rebuilt.
Incremental scans include files touched by intervening commits, including edits
later reverted before a successful sync.

Configure **Settings → Secrets and variables → Actions** in GitHub:

- Add the repository secret `TRANSLATION_API_KEY` for an OpenAI project with API billing.
- Optionally set repository variable `TRANSLATION_MODEL`; the default is `gpt-4.1-mini`.
- Allow the workflow's GitHub token to write contents, create pull requests and
  dispatch workflows. Enable **Allow GitHub Actions to create and approve pull
  requests** in the repository's Actions settings; the workflow does not approve
  or merge its pull requests.

The key is needed only when translations are missing. The workflow sends those
new English strings/templates to OpenAI, validates the results, and commits only
the JSON catalogs, generated Dart catalog and source index as `github-actions[bot]`.
It checks formatting, analyzes the app and runs the full test suite before that
commit. Unprotected feature branches receive a non-forced catalog commit. The
default branch and other protected branches receive a separate bot branch and
pull request instead of a direct push. Since a GitHub-token push or pull request
does not start other workflows automatically, the sync action explicitly
dispatches Commit Guard and PR Title Check on the generated branch. It never
approves or merges the PR. Source-head checks prevent publishing results for a
branch that advanced during translation; bot commits also avoid recursive syncs.

Fork pull requests receive a read-only `--check` run. They never receive the API
secret or a write token. A failed check asks the contributor to synchronize locally
using their own key, or a maintainer to move the changes to a trusted branch. Trusted
repository branches synchronize through the push workflow instead of a competing
pull-request check.

To audit everything locally or bootstrap the source index:

```sh
TRANSLATION_API_KEY=... dart run tool/sync_i18n.dart --all
```

To check the strings in a commit range without API calls or file changes:

```sh
dart run tool/sync_i18n.dart --base BASE_SHA --head HEAD_SHA --check
```
