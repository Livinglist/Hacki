import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/logger/custom_log_filter.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';

/// Global [GetIt.instance].
final GetIt locator = GetIt.instance;

/// Set up [GetIt] locator.
Future<void> setUpLocator() async {
  final File logOutputFile = await LogUtils.initLogFile();

  locator
    ..registerSingleton<Logger>(
      Logger(
        filter: CustomLogFilter(),
        printer: LogUtils.logPrinter,
        output: LogUtils.logOutput(logOutputFile),
      ),
    )
    ..registerSingleton<PreferenceRepository>(PreferenceRepository())
    ..registerSingleton<NetworkProxyService>(NetworkProxyService());

  // The proxy has to be in place before anything below makes a request.
  await locator.get<NetworkProxyService>().init();

  RemoteConfigState remoteConfig() => locator.get<RemoteConfigCubit>().state;

  locator
    ..registerSingleton<SembastRepository>(SembastRepository())
    ..registerSingleton<RemoteConfigRepository>(RemoteConfigRepository())
    ..registerSingleton<RemoteConfigCubit>(
      RemoteConfigCubit(
        updateWidgetSelector: Platform.isIOS || Platform.isAndroid
            ? StoryWidgetService.updateStorySelector
            : null,
      ),
    )
    ..registerSingleton<HackerNewsRepository>(HackerNewsRepository())
    ..registerSingleton<HackerNewsWebRepository>(HackerNewsWebRepository())
    ..registerSingleton<HistoryRepository>(HistoryRepository())
    ..registerSingleton<SearchRepository>(SearchRepository())
    ..registerSingleton<AuthRepository>(
      AuthRepository(remoteConfig: remoteConfig),
    )
    ..registerSingleton<PostRepository>(
      PostRepository(remoteConfig: remoteConfig),
    )
    ..registerSingleton<OfflineRepository>(OfflineRepository())
    ..registerSingleton<CollapseStateCacheRepository>(
      CollapseStateCacheRepository(),
    )
    ..registerSingleton<DraftCache>(DraftCache())
    ..registerSingleton<CommentCache>(CommentCache())
    ..registerSingleton<LocalNotificationService>(LocalNotificationService())
    ..registerSingleton(AppLifecycleService())
    ..registerSingleton(AppReviewService())
    ..registerSingleton<RouteObserver<ModalRoute<dynamic>>>(
      RouteObserver<ModalRoute<dynamic>>(),
    );
}
