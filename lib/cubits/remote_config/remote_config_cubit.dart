import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hacki/config/hn_selectors.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/repositories/remote_config_repository.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

part 'remote_config_state.dart';

class RemoteConfigCubit extends HydratedCubit<RemoteConfigState> with Loggable {
  RemoteConfigCubit({
    RemoteConfigRepository? remoteConfigRepository,
    Future<void> Function(String)? updateWidgetSelector,
  }) : _remoteConfigRepository =
           remoteConfigRepository ?? locator.get<RemoteConfigRepository>(),
       super(const RemoteConfigState.init()) {
    unawaited(_refresh(updateWidgetSelector));
  }

  final RemoteConfigRepository _remoteConfigRepository;

  Future<void> _refresh(
    Future<void> Function(String)? updateWidgetSelector,
  ) async {
    final RemoteConfigState config;
    try {
      final Map<String, dynamic> data = await _remoteConfigRepository
          .fetchRemoteConfig();
      if (isClosed) return;

      // Only replace the last working config once every key has passed.
      config = RemoteConfigState(data: data, requireComplete: true);
    } on Object catch (error, stackTrace) {
      if (isClosed) return;
      logWarning(
        'Keeping the current remote config.',
        error: error,
        stackTrace: stackTrace,
      );
      return;
    }
    emit(config);
    await updateWidgetSelector?.call(config.widgetStorySelector);
  }

  @override
  RemoteConfigState? fromJson(Map<String, dynamic> json) {
    try {
      return RemoteConfigState(data: json);
    } on FormatException catch (error) {
      logWarning('Ignoring invalid cached remote config.', error: error);
      return null;
    }
  }

  @override
  Map<String, dynamic> toJson(RemoteConfigState state) => state.data;

  @override
  String get logIdentifier => 'RemoteConfigCubit';
}
