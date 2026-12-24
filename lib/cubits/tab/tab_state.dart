part of 'tab_cubit.dart';

class TabState extends Equatable {
  const TabState({required this.tabs});

  final List<StoryType> tabs;

  /// The remaining lists in declaration order.
  ///
  /// Deriving the choices from [tabs] makes a displaced tab available again
  /// without storing a separate order for the alternatives.
  Iterable<StoryType> get availableTabs =>
      StoryType.values.where((StoryType tab) => !tabs.contains(tab));

  @override
  List<Object?> get props => <Object?>[tabs];
}
