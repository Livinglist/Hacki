import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/remote_config/remote_config_state.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/repositories/remote_config_repository.dart';
import 'package:hacki/services/story_widget_service.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

export 'remote_config_state.dart';

class RemoteConfigCubit extends HydratedCubit<RemoteConfigState> with Loggable {
  RemoteConfigCubit({RemoteConfigRepository? remoteConfigRepository})
    : _remoteConfigRepository =
          remoteConfigRepository ?? locator.get<RemoteConfigRepository>(),
      super(const RemoteConfigState.init()) {
    unawaited(_refresh());
  }

  final RemoteConfigRepository _remoteConfigRepository;

  Future<void> _refresh() async {
    final RemoteConfigState config;
    try {
      final Map<String, dynamic> data = await _remoteConfigRepository
          .fetchRemoteConfig();
      if (isClosed) return;

      // Only replace the last working config once every key has passed.
      config = RemoteConfigState.fromJson(data);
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
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      await StoryWidgetService.updateStorySelector(config.widgetStorySelector);
    }
  }

  @override
  RemoteConfigState? fromJson(Map<String, dynamic> json) {
    try {
      return RemoteConfigState.fromJson(json, requireComplete: false);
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
