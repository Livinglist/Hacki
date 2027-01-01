part of 'tab_cubit.dart';

/// Both sections of Tab Settings in their saved order.
class TabState extends Equatable {
  const TabState({required this.tabs, required this.availableTabs});

  TabState.fromPreferences(PreferenceState preferences)
    : tabs = preferences.tabs,
      availableTabs = preferences.availableTabs;

  final List<StoryType> tabs;
  final List<StoryType> availableTabs;

  /// The null row marks the divider and counts toward both drag indices.
  List<StoryType?> get rows => <StoryType?>[...tabs, null, ...availableTabs];

  @override
  List<Object?> get props => <Object?>[tabs, availableTabs];
}
