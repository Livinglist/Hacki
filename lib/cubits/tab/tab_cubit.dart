import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';

part 'tab_state.dart';

/// Keeps the home bar and its settings editor in sync with [PreferenceCubit].
class TabCubit extends Cubit<TabState> with Loggable {
  TabCubit({required PreferenceCubit preferenceCubit})
    : _preferenceCubit = preferenceCubit,
      super(TabState(tabs: preferenceCubit.state.tabs)) {
    _tabsSubscription = _preferenceCubit.stream
        .map((PreferenceState s) => s.tabs)
        .distinct(listEquals)
        .listen((List<StoryType> tabs) {
          logInfo('updating tabs to $tabs');
          emit(TabState(tabs: tabs));
        });
  }

  final PreferenceCubit _preferenceCubit;
  late final StreamSubscription<List<StoryType>> _tabsSubscription;

  /// Reorders the home tabs or moves a tab across the divider.
  ///
  /// Flutter's `onReorderItem` gives the insertion index after removing the
  /// source row. A drop at the divider therefore removes an active tab or
  /// appends an available one, depending on which side the drag started on.
  void reorder(int oldIndex, int newIndex) {
    final int divider = state.tabs.length;
    if (oldIndex == divider || oldIndex == newIndex) return;
    if (oldIndex > divider && newIndex > divider) return;
    if (divider == 1 && oldIndex == 0) return;

    final List<StoryType> tabs = List<StoryType>.of(state.tabs);
    if (oldIndex < divider) {
      final StoryType tab = tabs.removeAt(oldIndex);
      if (newIndex < divider) tabs.insert(newIndex, tab);
    } else {
      final StoryType tab = state.availableTabs[oldIndex - divider - 1];
      if (tabs.length == StoryType.defaultTabs.length) {
        // At capacity a drop just above the divider replaces the last tab.
        tabs[newIndex == divider ? divider - 1 : newIndex] = tab;
      } else {
        tabs.insert(newIndex, tab);
      }
    }
    _save(tabs);
  }

  /// Restores the original five tabs in their default order.
  void reset() => _save(StoryType.defaultTabs);

  void _save(List<StoryType> tabs) {
    if (listEquals(tabs, state.tabs)) return;
    // Update the drag handles before Flutter lays out the reordered rows.
    // Waiting for the preference stream leaves their indices one frame behind.
    emit(TabState(tabs: tabs));
    _preferenceCubit.update(TabOrderPreference.fromTabs(tabs));
  }

  @override
  Future<void> close() async {
    await _tabsSubscription.cancel();
    return super.close();
  }

  @override
  String get logIdentifier => 'TabCubit';
}
