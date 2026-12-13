# Native comment translation

## User controls

Settings has a Translation section immediately below the app Language setting.
It groups Translation Language with Show Translations Automatically. The target
defaults to Off and is independent of the app's display language. Choosing a
target makes comment translation available; choosing Off disables it. Both
translation preferences survive app restarts and reset with other preferences.

Show Translations Automatically defaults to on. When on, newly opened threads
show translated comments if a target is configured. When off, threads start with
original English comments and the user taps the app bar action to show their
translations. This setting controls new threads; changing it leaves an open
thread's current show/hide choice intact.

The Item app bar has a translation action when a target is configured. It hides
or displays translations for that thread without changing the saved target.
Hiding is available while translation is in progress and immediately restores
original text. Target-language changes preserve an open thread's current display
choice; changing from Off to a target uses the thread's initial display default.
Both phone and tablet Item screens use these controls; Home has no translation
action.

## Native engines

- Android uses ML Kit on-device translation with English as the source. Models
  download on demand. Each batch shares one translator and model preparation.
  Simplified Chinese is explicit (`zh-Hans`); ML Kit does not provide a
  Traditional Chinese output model.
- iOS uses Apple's Translation framework with English as the source
  through a persistent SwiftUI `translationTask`. Its session prepares once,
  consumes ordered batches, and stays inside the task's lifetime. A language
  change replaces the host after its current batch; backgrounding cancels it.
  Inactive work waits for activation. It requires a physical device supporting
  Apple Translation (iOS 18+); the simulator reports translation unavailable.
  Apple's system UI handles model-download authorization. Failed preparation is
  remembered until an explicit recovery action, preventing repeated prompts for
  every queued comment.

Comment source text is always English. Both native engines use English
explicitly, so English is not offered as a target; a previously saved English
target shows as Off and leaves the text unchanged.
Language-pair support and first-use model downloads depend on the native engine. A configured target that is unavailable on the device
retains originals and exposes an error/retry path. There is no remote
translation service or provider API key. Native model downloads use the
platform's networking rather than Hacki's Dart network proxy.

## Flutter integration

`NativeTranslationService` bridges the `hacki/translation` method channel. It
limits concurrency and deduplicates requests by comment ID, target language,
and source version. Successful results are saved in a Hive lazy box under the
comment ID and normalized target language, with a bounded hot memory cache.
Opening another thread or restarting the app reuses those results without
native translation work. Each saved entry also records the original source;
edited comment text requires a new translation. Older in-flight versions cannot
overwrite a newer cached result. Translation protects URLs, complete email
addresses, code blocks, paragraph breaks, and emphasis markers, splitting prose
into bounded native requests. Translation quality depends on the context
available within each prose fragment.

The `translateBatch` channel method receives at most 32 prose chunks totaling
16,000 UTF-16 units; each Dart chunk is at most 3,000 units without splitting a
surrogate pair. Protected content, punctuation-only runs, and surrounding
whitespace stay local. Ordered results are validated before reconstructing the
comment; failed or malformed batches never cache partial comments. Native
handlers retain the scalar `translate` method for compatibility. Optional
`RetryableTranslationService` recovery resets native preparation failures before
new batches on explicit retry, re-enable, target changes, thread entry, or resume;
it leaves successful translations cached.

Each Item screen provides a `TranslationCubit` for display state and a
`CommentsCubit` that owns translation orchestration. `CommentsCubit` initializes
translation from preferences, queues eligible root and loaded comments as data
arrives or changes, and responds to target changes, show/hide, and retry.
Candidates update incrementally for comment arrivals and edits; collapse
and new-marker changes do not rescan the thread. Controls and bulk data resets
rebuild the queue. At most two comments translate at once. Dispatch stops while
translation display is switched off, the app is inactive or backgrounded, or the
screen is closing.
A generation identity prevents requests completed after hide, target changes,
backgrounding, or disposal from changing the display. Shared native work can
finish into the cache after hide. Returning from the background automatically
retries failed and interrupted comments while retaining successful translations
and the user's translation setting. Background cancellations do not show an
error snackbar. Brief inactivity, such as a model-permission sheet, pauses new
work without invalidating active requests or repeatedly retrying a denied
permission. Other failures retain readable originals and successful translations;
Retry or hiding/showing can retry them.

`TranslatedText` only displays translation state. Widgets, visibility changes,
and rendering callbacks do not start translation work. `CommentsCubit` queues
the root comment and loaded replies regardless of their hidden or collapsed
state, including descendants beneath hidden or collapsed parents. Blocked,
deleted, dead, and pending comments are excluded; unblocking makes comments
eligible again. Collapsed previews and expanded bodies share the same comment
ID and language cache entry. Translation does not
fetch additional HN comments or mutate `Item.text`, parsed original elements,
offline caches, or reply/edit input.

Translated rendering reconstructs rich spans, retains clickable URLs, and uses
the displayed text for selection menus and accessibility. Wikipedia and
Wiktionary lookups use the language currently displayed by the comment; original
English text opens the English editions, including while a translation is
pending, failed, or hidden. Selected titles are encoded as URL path segments.
Time Machine and in-thread search retain the same thread translation controller
across their routes, so their comments follow its target and show/hide choice.
`CommentsCubit` queues cached-only Time Machine ancestors while the dialog is
open. Search matching and navigation still use original comment models. Global
search, article content, sharing, story titles, and reply composition retain
their existing behavior. Settings → Clear cache clears the
stored translations and hot cache. Failed translations are not cached. The Hive
cache uses the app's temporary directory, so the operating system may purge it;
downloaded native models are managed by the platforms.

## Validation

Deterministic tests cover preference persistence and placement, configured/off
controls, hiding while pending, content and target cache invalidation,
deduplication/concurrency, stale completions, failures/retry, source formatting,
the English-target no-op, and headless comment-load scheduling. Cache tests also
cover ID/language isolation, storage reopen, hot-cache eviction, edits and clear
races. Hidden-comment tests verify that newly loaded descendants translate before
being revealed. Collapsed-preview tests verify reuse through collapse and
expansion, including intermediate animation frames.
Lifecycle tests cover automatic retry on resume, late background cancellations,
retained successes, permission-sheet inactivity, and preserving Off/hidden mode.
Real-route tests cover Time Machine and in-thread search provider scopes,
translated bodies, hide/show, and cache reuse.

A synthetic 500-comment probe reduced formatted-thread channel calls from
3,000–3,500 scalar calls to 500 batches; cached revisits used zero native calls.
Single-paragraph comments still use one batch each, while iOS reuses the hosting
task/session across them. These are call counts, not physical-device timings.

Run Flutter formatting, analysis, and the test suite before publishing changes.
The macOS PR checks also typecheck the native bridge against Apple's simulator
SDK and the real Flutter framework.
Native compilation and first-use model download/permission flows also require
Android and physical iOS device validation; Flutter tests mock the native
channel and cannot verify model quality or platform UI.
