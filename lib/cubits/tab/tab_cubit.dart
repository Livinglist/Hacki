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
/// Both drag gestures write the preference. The subscription also picks up
/// changes made outside the editor, such as restoring the default settings.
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

  /// Moves an active tab to [endIndex] within the top row.
  ///
  /// Flutter's `onReorderItem` already accounts for removing the tab at
  /// [startIndex], so [endIndex] is the final insertion index.
  void update(int startIndex, int endIndex) {
    logDebug('updating ${state.tabs} by moving $startIndex to $endIndex');
    final List<StoryType> updatedTabs = List<StoryType>.from(state.tabs);
    final StoryType tab = updatedTabs.removeAt(startIndex);
    updatedTabs.insert(endIndex, tab);

    _preferenceCubit.update(TabOrderPreference.fromTabs(updatedTabs));
  }

  /// Replaces the active tab at [index] while preserving the other positions.
  ///
  /// The displaced tab returns to [TabState.availableTabs]. Dropping an
  /// already active tab here has no effect.
  void replace(int index, StoryType tab) {
    if (state.tabs.contains(tab)) return;
    final List<StoryType> updatedTabs = List<StoryType>.of(state.tabs)
      ..[index] = tab;
    _preferenceCubit.update(TabOrderPreference.fromTabs(updatedTabs));
  }

  @override
  Future<void> close() async {
    await _tabsSubscription.cancel();
    return super.close();
  }

  @override
  String get logIdentifier => 'TabCubit';
}
