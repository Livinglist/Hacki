import 'package:hacki/l10n/l10n.dart';

enum DiscoverableFeature {
  addStoryToFavList(featureId: 'add_story_to_fav_list'),
  settingsShortcutOnItemScreen(featureId: 'settings_shortcut_on_item_screen'),
  login(featureId: 'log_in'),
  pinToTop(featureId: 'pin_to_top'),
  jumpUpButton(featureId: 'jump_up_button_with_long_press'),
  jumpDownButton(featureId: 'jump_down_button_with_long_press'),
  searchInThread(featureId: 'search_in_thread');

  const DiscoverableFeature({required this.featureId});

  /// Feature ids for feature discovery.
  final String featureId;
  String get title => switch (this) {
    addStoryToFavList => 'Fav a Story'.i18n,
    settingsShortcutOnItemScreen => 'Go to Settings'.i18n,
    login => 'Log in for more'.i18n,
    pinToTop => 'Pin a Thread'.i18n,
    jumpUpButton => 'Shortcut'.i18n,
    jumpDownButton => 'Shortcut'.i18n,
    searchInThread => 'Search in Thread'.i18n,
  };
  String get description => switch (this) {
    addStoryToFavList => 'Add it to your favorites.'.i18n,
    settingsShortcutOnItemScreen =>
      'Tap to adjust thread appearance in Settings.'.i18n,
    login =>
      'Log in with your Hacker News account to view your '
              'past stories and comments and receive in-app '
              'notifications when someone replies to them.'
          .i18n,
    pinToTop =>
      'Save this story or comment thread to Pins on your '
              'home screen.'
          .i18n,
    jumpUpButton =>
      'Tap this button to go to the previous root-level '
              'comment.\n\nLong press to jump to the beginning of '
              'the thread.\n\nDrag to move the button around.'
          .i18n,
    jumpDownButton =>
      'Tap this button to go to the next root-level '
              'comment.\n\nLong press to jump to the end of the '
              'thread.\n\nDrag to move the button around.'
          .i18n,
    searchInThread => 'Search for comments in this thread.'.i18n,
  };
}
