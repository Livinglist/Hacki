part of 'tab_cubit.dart';

/// The current home tabs in display order.
class TabState extends Equatable {
  const TabState({required this.tabs});

  final List<StoryType> tabs;

  /// Returning a tab to this section always restores its original position
  /// relative to the other available tabs, regardless of the drop location.
  List<StoryType> get availableTabs =>
      StoryType.values.where((StoryType tab) => !tabs.contains(tab)).toList();

  /// The null row marks the divider and counts toward both drag indices.
  List<StoryType?> get rows => <StoryType?>[...tabs, null, ...availableTabs];

  @override
  List<Object?> get props => <Object?>[tabs];
}
