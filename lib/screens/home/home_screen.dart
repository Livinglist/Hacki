import 'dart:async';
import 'dart:convert';

import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/config/router.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/main.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/home/widgets/widgets.dart';
import 'package:hacki/screens/item/widgets/login_dialog.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:responsive_builder/responsive_builder.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static const String routeName = '/';

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with RouteAware, ItemActionMixin, Loggable {
  // Keep the selected page when switching between mobile and split layouts.
  final GlobalKey<State<HomeTabs>> _tabsKey = GlobalKey<State<HomeTabs>>();
  late final StreamSubscription<List<SharedMediaFile>>
  intentDataStreamSubscription;
  late final StreamSubscription<String?> notificationStreamSubscription;
  late final StreamSubscription<String?> siriSuggestionStreamSubscription;
  late final StreamSubscription<StoriesDownloadStatus>
  downloadStreamSubscription;

  late final StreamSubscription<String> _loginSubscription;
  bool _promptingForLogin = false;

  Future<void> _promptForLogin(String account) async {
    if (_promptingForLogin || !mounted) return;
    final AuthState auth = context.read<AuthBloc>().state;
    if (!auth.isLoggedIn || auth.username != account) return;
    _promptingForLogin = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => LoginDialog(reauthenticate: account),
      );
    } finally {
      _promptingForLogin = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _loginSubscription = context.read<AuthBloc>().loginRequired.listen(
      _promptForLogin,
    );

    downloadStreamSubscription = context
        .read<StoriesBloc>()
        .stream
        .map((StoriesState state) => state.downloadStatus)
        .distinct()
        .listen((StoriesDownloadStatus status) {
          if (status == StoriesDownloadStatus.finished) {
            DialogProxy.showDownloadCompletedDialog();
          }
        });

    ReceiveSharingIntent.instance.getInitialMedia().then(
      onShareExtensionTapped,
    );

    intentDataStreamSubscription = ReceiveSharingIntent.instance
        .getMediaStream()
        .listen(onShareExtensionTapped);

    if (!selectNotificationSubject.hasListener) {
      notificationStreamSubscription = selectNotificationSubject.stream.listen(
        onNotificationTapped,
      );
    }

    if (!siriSuggestionSubject.hasListener) {
      siriSuggestionStreamSubscription = siriSuggestionSubject.stream.listen(
        onSiriSuggestionTapped,
      );
    }

    SchedulerBinding.instance
      ..addPostFrameCallback((_) => unawaited(applyIosLaunchDeepLink()))
      ..addPostFrameCallback((_) {
        final ModalRoute<dynamic>? route = ModalRoute.of(context);

        if (route == null) return;

        locator.get<RouteObserver<ModalRoute<dynamic>>>().subscribe(
          this,
          route,
        );
      });
  }

  @override
  void dispose() {
    _loginSubscription.cancel();
    intentDataStreamSubscription.cancel();
    notificationStreamSubscription.cancel();
    siriSuggestionStreamSubscription.cancel();
    downloadStreamSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BlocBuilder<PreferenceCubit, PreferenceState>
    homeScreen = BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.isRichStoryTileEnabled != current.isRichStoryTileEnabled ||
          previous.isMetadataEnabled != current.isMetadataEnabled ||
          previous.isSwipeGestureEnabled != current.isSwipeGestureEnabled ||
          previous.isDividerEnabled != current.isDividerEnabled ||
          previous.isStoryTilePreviewImageEnabled !=
              current.isStoryTilePreviewImageEnabled ||
          previous.isHackerNewsThemeEnabled != current.isHackerNewsThemeEnabled,
      builder: (BuildContext context, PreferenceState preferenceState) {
        final PinState pinState = context.watch<PinCubit>().state;
        final bool hasPins = pinState.pinnedItems.isNotEmpty;
        final Widget header = AnimatedSize(
          duration: AppDurations.ms300,
          child: hasPins
              ? ListTile(
                  leading: const Icon(Icons.push_pin),
                  title: Text(
                    '{count, plural, one{{count} '
                            'Pin} other{{count} Pins}}'
                        .i18nWith(<String, Object>{
                          'count': pinState.pinnedItems.length,
                        }),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    context.go(Paths.pins.landing);
                  },
                )
              : const SizedBox.shrink(),
        );
        final List<StoryType> tabs = context.select(
          (TabCubit cubit) => cubit.state.tabs,
        );
        return HomeTabs(
          key: _tabsKey,
          tabs: tabs,
          isHackerNewsThemeEnabled: preferenceState.isHackerNewsThemeEnabled,
          isSwipeGestureEnabled: preferenceState.isSwipeGestureEnabled,
          profile: const ProfileScreen(),
          pages: <Widget>[
            for (final StoryType type in tabs)
              if (!type.isStoryList)
                HnListView(
                  key: ValueKey<StoryType>(type),
                  type: type,
                  header: header,
                )
              else
                StoriesListView(
                  key: ValueKey<StoryType>(type),
                  storyType: type,
                  header: header,
                  onStoryTapped: context.onStoryTapped,
                ),
          ],
        );
      },
    );

    if (context.watch<SplitViewCubit>().state.enabled) {
      return ScreenTypeLayout.builder(
        mobile: (BuildContext context) {
          context.read<SplitViewCubit>().disableSplitView();
          return MobileHomeScreen(homeScreen: homeScreen);
        },
        tablet: (BuildContext context) {
          context.read<SplitViewCubit>().enableSplitView();
          return TabletHomeScreen(homeScreen: homeScreen);
        },
      );
    } else {
      context.read<SplitViewCubit>().disableSplitView();
      return MobileHomeScreen(homeScreen: homeScreen);
    }
  }

  void onShareExtensionTapped(List<SharedMediaFile>? event) {
    logInfo('share intent received: $event');

    if (event == null) return;

    final int? id = event.firstOrNull?.path.itemId;

    if (id != null) {
      locator.get<HackerNewsRepository>().fetchItem(id: id).then((Item? item) {
        logInfo('item fetched successfully: $item');
        if (item != null) {
          goToItemScreen(
            args: ItemScreenArgs(item: item),
            forceNewScreen: true,
          );
        }
      });
    }
  }

  Future<void> onSiriSuggestionTapped(String? id) async {
    if (id == null) return;
    final int? storyId = int.tryParse(id);
    if (storyId == null) return;

    await locator.get<HackerNewsRepository>().fetchStory(id: storyId).then((
      Story? story,
    ) {
      if (story == null) {
        showErrorSnackBar();
        return;
      }
      final ItemScreenArgs args = ItemScreenArgs(item: story);
      goToItemScreen(args: args);
    });
  }

  Future<void> onNotificationTapped(String? payload) async {
    if (payload == null) return;

    final Map<String, dynamic> payloadJson =
        jsonDecode(payload) as Map<String, dynamic>;

    final int? storyId = payloadJson['storyId'] as int?;
    final int? commentId = payloadJson['commentId'] as int?;

    if (storyId != null && commentId != null) {
      context.read<NotificationCubit>().markAsRead(commentId);

      await locator.get<HackerNewsRepository>().fetchStory(id: storyId).then((
        Story? story,
      ) {
        if (story == null) {
          showErrorSnackBar();
          return;
        }
        final ItemScreenArgs args = ItemScreenArgs(item: story);
        goToItemScreen(args: args);
      });
    }
  }

  @Deprecated('For debugging only')
  void clearFeatureDiscoveryPreferences(BuildContext context) {
    FeatureDiscovery.clearPreferences(context, <String>[
      DiscoverableFeature.login.featureId,
      DiscoverableFeature.addStoryToFavList.featureId,
      DiscoverableFeature.settingsShortcutOnItemScreen.featureId,
      DiscoverableFeature.pinToTop.featureId,
    ]);
  }

  @override
  String get logIdentifier => 'HomeScreen';
}
