# Hacki comment translation plan

Implementation proposal based on inspection of `Livinglist/Hacki` on its default branch (`master`). This document covers the design and validation plan; it does not implement runtime translation.

## Scope and proposed behavior

Add a translation action to the Home header and Item app bar. Tapping it enables translated content; tapping it again immediately restores originals without refetching Hacker News data. Start with translation off and keep the mode transient and local to the screen. Share cached translation results between screens.

**Home scope to settle:** Home currently renders story feeds and Profile, not comment lists. The proposed default is to translate story titles on Home and comments on Item. Confirm the Home scope before implementation. If the intended scope is strictly comments, the Home action should instead operate on the active tablet detail thread, share that thread's toggle state, and be disabled when there is no active thread; phone Home has no comment content to translate. Title translation requires an explicit scope decision.

For Item, include the root item when it is a comment, plus displayed replies and comments loaded later. Story titles, story bodies, article web views, reply composition, and unrelated search/share screens are outside the comment-only Item scope.

Translate into the resolved app language, including the device language when the setting is System. Preserve region/script distinctions supported by the provider, particularly Simplified and Traditional Chinese. Do not treat the saved empty System preference as a target-language code. A separate language picker can follow later.

## 1. Establish the runtime translation provider

There is no runtime content translator in the inspected app. `lib/l10n/l10n.dart` handles static UI labels; `tool/i18n/openai_translator.dart` is developer tooling and must not become a mobile runtime dependency.

Introduce a provider-neutral `TranslationRepository` and an injectable service adapter. Before implementation, select the provider and verify language support, text limits, markup handling, latency, and cost. A backend-mediated provider is a practical cross-platform starting point; OpenAI is one option already used by developer tooling, not an existing runtime capability. Keep any provider secret on the server. If using Hacki's optional Go backend, translation requires a new bounded endpoint, configuration, and appropriate authorization/quotas rather than treating the existing HN proxy as a translator. A shared key embedded in the app is insufficient protection for a paid service. The feature must fail gracefully when no translation service is configured.

Use automatic source-language detection. Leave content in the target language unchanged and avoid making assumptions that all HN prose is English.

## 2. Add translation state without changing HN models

Add a `TranslationCubit`/state with `enabled`, resolved target language, and per-content pending/success/failure entries. Provide it at the Home scope and at both phone and tablet Item entry points. Avoid adding translation concerns to the already substantial `CommentsCubit` fetching/navigation state.

Keep canonical `Item.text`, `Buildable.elements`, and existing comment/offline caches unchanged. Store translations separately, keyed by item ID, a fingerprint of the original content, normalized target language, and provider/version. Bound cache size, deduplicate in-flight requests, and invalidate naturally when a comment is edited or the target language changes. Start with an in-memory cache; persistent offline translation storage can be a later addition.

Translate visible and near-visible eligible content first with bounded concurrency. When enabled, newly loaded or expanded comments join the queue. Skip hidden, blocked, deleted, dead, empty, and still-collapsed content. Starting translation must not trigger fetching the entire thread.

Use a generation/request identity so undo, language changes, thread replacement, and disposal cannot apply stale results. Undo cancels queued work immediately and hides every translation. In-flight shared requests may finish into the cache but must never turn translation back on.

## 3. Build one reusable app bar action

Create `TranslationIconButton`, with localized tooltips and accessibility labels:

- Off: “Translate comments” (or “Translate titles” on Home if that scope is chosen).
- On: selected/highlighted state and “Show originals.”
- Loading: a small progress indicator while retaining an enabled Undo action.
- Partial failure: keep successful translations visible, leave failed comments original, and offer a non-blocking retry. Avoid a snackbar per failed comment.

Insert the Item action in `lib/screens/item/widgets/custom_app_bar.dart`, which is used by phone and tablet. Home uses a `PreferredSize` header rather than a conventional `AppBar`; update `lib/screens/home/home_screen.dart` to place the scrollable `CustomTabBar` and trailing action in a row. Disable or hide the Home action on Profile or when its chosen content scope is empty. Verify narrow phone widths, tablet split panes, large text, and Hacker News theme before settling action ordering.

## 4. Render translated content safely and consistently

Add an explicit display-content input to `ItemText` and the relevant `CommentTile` call sites rather than replacing the original model. Opt in from the intended screens; do not globally translate every `ItemText` in search, ancestor dialogs, or image sharing. Include a subtle translated indicator so partial results are understandable. Reuse cached translated text in collapsed previews once available.

Preserve paragraph structure, emphasis, links and their exact destinations, and code. Translate prose using a structured representation or a provider with validated markup support; do not flatten all content or trust arbitrary generated HTML. Rebuild translated `Element` data using the existing parser/rendering pipeline, preserving protected code/URL segments and falling back to the original if reconstruction fails.

`ItemText` currently renders `Buildable.elements`, supplies `item.text` for semantics, and its context menu derives selection ranges from the original text. Update the renderer, semantics, and selection menu together to consume the same displayed content. Otherwise a translation of a different length can produce incorrect selected text or range errors. Keep the canonical item for identity, voting, edit/reply actions, filters, and links; copy of selected text should match what is displayed.

In-thread search remains an original-content search for the first version; do not apply original-text highlight offsets to translated text. Search results, ancestor dialogs, and share-as-image retain their existing original-content behavior until explicitly included. Preserve the reading anchor when translation changes comment heights; do not reset scroll, collapse state, or navigation history.

## 5. Handle unavailable translations

Display originals while each translation is pending or unavailable. Keep successes when another request fails. Reuse valid memory-cached translations without a network request; in offline mode, show only already-cached translations and retain originals for cache misses. Explain once when a requested translation is unavailable. Unsupported target languages and an unconfigured service should have clear, localized feedback and must leave content readable.

## 6. Validate before shipping

Use a fake translation service for deterministic tests:

- Toggle on, undo while pending, rapid on/off/on, and late responses after navigation/disposal.
- Shared request deduplication, edited-content cache misses, locale/script changes, bounded work, and partial failures.
- Root comments, pagination/lazy loading, expanded/collapsed content, and blocked/deleted exclusions.
- Links, code, formatting, selection/copy with different text lengths, and screen-reader output.
- Original edit/reply content, scroll anchor, collapse/navigation state, and unchanged original caches.
- Phone and tablet action placement, split-view thread changes, large text, and HN theme.

Then run the project's Flutter analysis and relevant tests and perform a small device smoke test against the selected provider. No tests were run for this planning-only task.

## Primary integration references

- [Home header](https://github.com/Livinglist/Hacki/blob/master/lib/screens/home/home_screen.dart)
- [Home tabs](https://github.com/Livinglist/Hacki/blob/master/lib/screens/widgets/custom_tab_bar.dart)
- [Phone/tablet Item providers](https://github.com/Livinglist/Hacki/blob/master/lib/screens/item/item_screen.dart)
- [Item app bar](https://github.com/Livinglist/Hacki/blob/master/lib/screens/item/widgets/custom_app_bar.dart)
- [Comment rendering](https://github.com/Livinglist/Hacki/blob/master/lib/screens/widgets/comment_tile.dart)
- [Rich/selectable text](https://github.com/Livinglist/Hacki/blob/master/lib/screens/widgets/item_text.dart)
- [Selection menu](https://github.com/Livinglist/Hacki/blob/master/lib/extensions/widget_extension.dart)

Implementation order: settle Home scope and provider, implement repository/state, implement display-content and selection support, wire app bar actions and lazy scheduling, then validate failure/lifecycle/layout behavior.
