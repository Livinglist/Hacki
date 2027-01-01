import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';

part 'tab_state.dart';

/// Keeps the home bar and its settings editor in sync with [PreferenceCubit].
class TabCubit extends Cubit<TabState> with Loggable {
  TabCubit({required PreferenceCubit preferenceCubit})
    : _preferenceCubit = preferenceCubit,
      super(TabState.fromPreferences(preferenceCubit.state)) {
    _tabsSubscription = _preferenceCubit.stream
        .map(TabState.fromPreferences)
        .distinct()
        .listen((TabState order) {
          logInfo('updating tabs to ${order.tabs}');
          emit(order);
        });
  }

  final PreferenceCubit _preferenceCubit;
  late final StreamSubscription<TabState> _tabsSubscription;

  /// Reorders either section or moves a tab across the divider.
  ///
  /// Flutter's `onReorderItem` gives the insertion index after removing the
  /// source row, so the remaining home tabs determine the divider's position.
  void reorder(int oldIndex, int newIndex) {
    final int divider = state.tabs.length;
    if (oldIndex == divider || oldIndex == newIndex) return;
    if (divider == 1 && oldIndex == 0) return;

    final List<StoryType> tabs = List<StoryType>.of(state.tabs);
    final List<StoryType> available = List<StoryType>.of(state.availableTabs);
    final StoryType tab = oldIndex < divider
        ? tabs.removeAt(oldIndex)
        : available.removeAt(oldIndex - divider - 1);

    if (newIndex > tabs.length) {
      available.insert(newIndex - tabs.length - 1, tab);
    } else {
      if (tabs.length == StoryType.defaultTabs.length) {
        // A drop just above the divider still takes the last home slot.
        available.insert(0, tabs.removeLast());
      }
      tabs.insert(min(newIndex, tabs.length), tab);
    }
    _save(tabs, available);
  }

  /// Restores the original five home tabs and the default available order.
  void reset() =>
      _save(StoryType.defaultTabs, const TabOrderPreference().availableTabs);

  void _save(List<StoryType> tabs, List<StoryType> availableTabs) {
    final TabState next = TabState(tabs: tabs, availableTabs: availableTabs);
    if (next == state) return;
    // Update the drag handles before Flutter lays out the reordered rows.
    // Waiting for the preference stream leaves their indices one frame behind.
    emit(next);
    _preferenceCubit.update(
      TabOrderPreference.fromTabs(tabs, availableTabs: availableTabs),
    );
  }

  @override
  Future<void> close() async {
    await _tabsSubscription.cancel();
    return super.close();
  }

  @override
  String get logIdentifier => 'TabCubit';
}
