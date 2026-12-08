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
    addStoryToFavList => 'modelFeatureAddStoryToFavListTitle'.i18n,
    settingsShortcutOnItemScreen =>
      'modelFeatureSettingsShortcutOnItemScreenTitle'.i18n,
    login => 'modelFeatureLoginTitle'.i18n,
    pinToTop => 'modelFeaturePinToTopTitle'.i18n,
    jumpUpButton => 'modelFeatureJumpUpButtonTitle'.i18n,
    jumpDownButton => 'modelFeatureJumpDownButtonTitle'.i18n,
    searchInThread => 'modelFeatureSearchInThreadTitle'.i18n,
  };
  String get description => switch (this) {
    addStoryToFavList => 'modelFeatureAddStoryToFavListDescription'.i18n,
    settingsShortcutOnItemScreen =>
      'modelFeatureSettingsShortcutOnItemScreenDescription'.i18n,
    login => 'modelFeatureLoginDescription'.i18n,
    pinToTop => 'modelFeaturePinToTopDescription'.i18n,
    jumpUpButton => 'modelFeatureJumpUpButtonDescription'.i18n,
    jumpDownButton => 'modelFeatureJumpDownButtonDescription'.i18n,
    searchInThread => 'modelFeatureSearchInThreadDescription'.i18n,
  };
}
