part of 'tab_cubit.dart';

class TabState extends Equatable {
  const TabState({required this.tabs});

  final List<StoryType> tabs;

  Iterable<StoryType> get availableTabs =>
      StoryType.values.where((StoryType tab) => !tabs.contains(tab));

  @override
  List<Object?> get props => <Object?>[tabs];
}
