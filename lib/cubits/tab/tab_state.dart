part of 'tab_cubit.dart';

class TabState extends Equatable {
  const TabState({required this.tabs});

  final List<StoryType> tabs;

  /// The remaining lists in declaration order.
  ///
  /// Deriving this row from [tabs] keeps each list in exactly one row and
  /// avoids storing a second order when a tab is displaced.
  Iterable<StoryType> get availableTabs =>
      StoryType.values.where((StoryType tab) => !tabs.contains(tab));

  @override
  List<Object?> get props => <Object?>[tabs];
}
