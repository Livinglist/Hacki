import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';

part 'tab_state.dart';

/// Keeps the home bar and its settings editor in sync with [PreferenceCubit].
///
/// The editor also tracks the order below the divider. A change to the
/// saved selection outside the editor restores the default order there.
class TabCubit extends Cubit<TabState> with Loggable {
  TabCubit({required PreferenceCubit preferenceCubit})
    : _preferenceCubit = preferenceCubit,
      super(TabState(tabs: preferenceCubit.state.tabs)) {
    _tabsSubscription = _preferenceCubit.stream
        .map((PreferenceState s) => s.tabs)
        .distinct(listEquals)
        .listen((List<StoryType> tabs) {
          // Keep the order below the divider when our own write comes back.
          if (listEquals(state.tabs, tabs)) return;
          logInfo('updating tabs to $tabs');
          emit(TabState(tabs: tabs));
        });
  }

  final PreferenceCubit _preferenceCubit;
  late final StreamSubscription<List<StoryType>> _tabsSubscription;

  /// Moves a tab within or between the two sections of Tab Settings.
  ///
  /// Flutter's `onReorderItem` gives the final index after the source row
  /// has been removed. Moving the divider or removing the last home tab
  /// has no effect, including through accessibility actions.
  void reorder(int oldIndex, int newIndex) {
    final int divider = state.tabs.length;
    if (oldIndex == divider || oldIndex == newIndex) return;
    if (divider == 1 && oldIndex == 0) return;

    final List<StoryType?> rows = state.rows;
    if (oldIndex > divider &&
        newIndex <= divider &&
        divider == StoryType.defaultTabs.length) {
      // Swap at capacity so all other home tabs stay in place. A drop
      // just above the divider targets the last occupied slot.
      final int slot = newIndex == divider ? divider - 1 : newIndex;
      final StoryType? displaced = rows[slot];
      rows[slot] = rows[oldIndex];
      rows[oldIndex] = displaced;
    } else {
      rows.insert(newIndex, rows.removeAt(oldIndex));
    }

    final int split = rows.indexOf(null);
    _save(
      TabState(
        tabs: rows.sublist(0, split).cast<StoryType>(),
        availableTabs: rows.sublist(split + 1).cast<StoryType>(),
      ),
    );
  }

  /// Restores the original five tabs and the default list of alternatives.
  void reset() => _save(const TabState(tabs: StoryType.defaultTabs));

  void _save(TabState next) {
    final bool changed = !listEquals(state.tabs, next.tabs);
    emit(next);
    if (changed) {
      _preferenceCubit.update(TabOrderPreference.fromTabs(next.tabs));
    }
  }

  @override
  Future<void> close() async {
    await _tabsSubscription.cancel();
    return super.close();
  }

  @override
  String get logIdentifier => 'TabCubit';
}
