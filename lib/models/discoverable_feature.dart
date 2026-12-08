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
    addStoryToFavList => L10n.current.modelFeatureAddStoryToFavListTitle,
    settingsShortcutOnItemScreen =>
      L10n.current.modelFeatureSettingsShortcutOnItemScreenTitle,
    login => L10n.current.modelFeatureLoginTitle,
    pinToTop => L10n.current.modelFeaturePinToTopTitle,
    jumpUpButton => L10n.current.modelFeatureJumpUpButtonTitle,
    jumpDownButton => L10n.current.modelFeatureJumpDownButtonTitle,
    searchInThread => L10n.current.modelFeatureSearchInThreadTitle,
  };
  String get description => switch (this) {
    addStoryToFavList => L10n.current.modelFeatureAddStoryToFavListDescription,
    settingsShortcutOnItemScreen =>
      L10n.current.modelFeatureSettingsShortcutOnItemScreenDescription,
    login => L10n.current.modelFeatureLoginDescription,
    pinToTop => L10n.current.modelFeaturePinToTopDescription,
    jumpUpButton => L10n.current.modelFeatureJumpUpButtonDescription,
    jumpDownButton => L10n.current.modelFeatureJumpDownButtonDescription,
    searchInThread => L10n.current.modelFeatureSearchInThreadDescription,
  };
}
