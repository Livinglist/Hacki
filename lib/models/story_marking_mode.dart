import 'package:hacki/l10n/l10n.dart';

/// Used for determining when to mark a story as read.
enum StoryMarkingMode {
  // Mark a story as read after user scrolls past it.
  scrollPast,
  // Mark a story as read after user taps on it.
  tap,
  // Mark a story as read after user scrolls past or taps on it, whichever
  // happens the first.
  scrollPastOrTap,
  swipeGestureOnly;

  String get label => switch (this) {
    scrollPast => 'modelStoryMarkingModeScrollPast'.i18n,
    tap => 'modelStoryMarkingModeTap'.i18n,
    scrollPastOrTap => 'modelStoryMarkingModeScrollPastOrTap'.i18n,
    swipeGestureOnly => 'modelStoryMarkingModeSwipeGestureOnly'.i18n,
  };

  bool get shouldDetectScrollingPast =>
      this == StoryMarkingMode.scrollPast ||
      this == StoryMarkingMode.scrollPastOrTap;

  bool get shouldDetectTapping =>
      this == StoryMarkingMode.tap || this == StoryMarkingMode.scrollPastOrTap;
}
