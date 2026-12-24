part of 'tab_cubit.dart';

/// The home tabs and the order of the alternatives in Tab Settings.
class TabState extends Equatable {
  const TabState({required this.tabs, List<StoryType>? availableTabs})
    : _availableTabs = availableTabs;

  final List<StoryType> tabs;
  final List<StoryType>? _availableTabs;

  /// Available tabs start in declaration order. Their drag order lasts for
  /// this session, while only the active tabs are saved as a preference.
  List<StoryType> get availableTabs =>
      _availableTabs ??
      StoryType.values.where((StoryType tab) => !tabs.contains(tab)).toList();

  /// A single list lets Flutter scroll during drags across the divider.
  ///
  /// The null row marks the divider and counts toward both drag indices.
  List<StoryType?> get rows => <StoryType?>[...tabs, null, ...availableTabs];

  @override
  List<Object?> get props => <Object?>[tabs, availableTabs];
}
