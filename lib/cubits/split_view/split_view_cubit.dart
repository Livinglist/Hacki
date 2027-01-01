import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

part 'split_view_state.dart';

class SplitViewCubit extends HydratedCubit<SplitViewState> with Loggable {
  SplitViewCubit({required PreferenceCubit preferenceCubit})
    : _preferenceCubit = preferenceCubit,
      super(const SplitViewState.init()) {
    _preferenceStateSubscription = _preferenceCubit.stream
        .map((PreferenceState prefState) => prefState.isSplitViewEnabled)
        .distinct()
        .listen(_updateEnabled);
  }

  final PreferenceCubit _preferenceCubit;
  late final StreamSubscription<bool> _preferenceStateSubscription;
  bool _supportsSplitView = false;

  void updateWindow({required bool supportsSplitView}) {
    _supportsSplitView = supportsSplitView;
    _updateEnabled(_preferenceCubit.state.isSplitViewEnabled);
  }

  void _updateEnabled(bool preferred) {
    final bool enabled = _supportsSplitView && preferred;
    if (state.enabled != enabled) emit(state.copyWith(enabled: enabled));
  }

  void updateItemScreenArgs(ItemScreenArgs args) {
    emit(state.copyWith(itemScreenArgs: args));
  }

  void zoom() => emit(
    state.copyWith(
      expanded: !state.expanded,
      resizingAnimationDuration: AppDurations.ms300,
    ),
  );

  void updateSubmissionPanelWidth(double width) => emit(
    state.copyWith(
      submissionPanelWidth: width,
      resizingAnimationDuration: Duration.zero,
    ),
  );

  @override
  String get logIdentifier => 'SplitViewCubit';

  static const String _submissionPanelWidthKey = 'submissionPanelWidth';

  @override
  SplitViewState? fromJson(Map<String, dynamic> json) {
    return state.copyWith(
      submissionPanelWidth: json[_submissionPanelWidthKey] as double?,
    );
  }

  @override
  Map<String, dynamic>? toJson(SplitViewState state) {
    return <String, dynamic>{
      _submissionPanelWidthKey: state.submissionPanelWidth,
    };
  }

  @override
  Future<void> close() {
    _preferenceStateSubscription.cancel();
    return super.close();
  }
}
