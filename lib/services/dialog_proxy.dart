import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/stories/stories_bloc.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/config/router.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/models/discoverable_feature.dart';
import 'package:hacki/models/item/item.dart';
import 'package:hacki/repositories/changelog_repository.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/home/widgets/widgets.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

abstract final class DialogProxy {
  static Future<void> showLaunchDialogs(
    BuildContext context, {
    required PreferenceRepository preferences,
  }) async {
    final String? version = await preferences.recordAppLaunch();
    if (!context.mounted) return;
    final ChangelogEntry? entry = version == null
        ? null
        : await ChangelogRepository(
            DefaultAssetBundle.of(context),
          ).forVersion(version);
    if (!context.mounted) return;
    if (entry != null) {
      final bool? openChangelog = await showDialog<bool>(
        context: context,
        builder: (_) => ReleaseNotesDialog(entry: entry),
      );
      if ((openChangelog ?? false) && context.mounted) {
        await context.push<void>(Paths.changelog.landing);
      }
    }

    final bool hasSeen = await preferences.hasSeenTour ?? false;
    if (!context.mounted) return;
    // A launch link may have opened an item while the notes were visible.
    if (GoRouter.of(context).state.uri.path != HomeScreen.routeName) return;

    if (!hasSeen) {
      preferences.markTourAsCompleted();
      await FeatureDiscovery.clearPreferences(
        context,
        DiscoverableFeature.values.map((DiscoverableFeature e) => e.featureId),
      );
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) => AlertDialog(
          title: Text('Welcome to Hacki!'.i18n),
          content: Text('Take a quick tour to see what Hacki can do?'.i18n),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                context.pop();
              },
              child: Text('No'.i18n),
            ),
            TextButton(
              onPressed: () {
                context.pop();
                FeatureDiscovery.discoverFeatures(context, <String>{
                  DiscoverableFeature.login.featureId,
                  DiscoverableFeature.searchInThread.featureId,
                  DiscoverableFeature.pinToTop.featureId,
                  DiscoverableFeature.addStoryToFavList.featureId,
                  DiscoverableFeature.settingsShortcutOnItemScreen.featureId,
                  DiscoverableFeature.jumpUpButton.featureId,
                  DiscoverableFeature.jumpDownButton.featureId,
                });
              },
              child: Text('Yes'.i18n),
            ),
          ],
        ),
      );
      return;
    }

    final ReviewRequestCubit reviewRequestCubit = context
        .read<ReviewRequestCubit>();
    if (!reviewRequestCubit.state.hasShown && reviewRequestCubit.feelingLucky) {
      reviewRequestCubit.markAsShown();
      await showModalBottomSheet<bool>(
        context: context,
        isDismissible: false,
        builder: (_) => const ReviewRequestBottomSheet(),
      );
    }
  }

  static void showSettingsBottomSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) {
        return SizedBox(
          height: MediaQuery.of(context).size.height - Dimens.pt120,
          child: const Column(
            children: <Widget>[Expanded(child: SettingsView())],
          ),
        );
      },
    );
  }

  static void showHackerNewsSearchBottomSheet(
    BuildContext context,
    String text,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.9,
          maxChildSize: 0.9,
          minChildSize: 0.7,
          builder: (BuildContext context, ScrollController scrollController) {
            return BlocProvider<SearchCubit>(
              create: (_) => SearchCubit()..search(text),
              child: SearchScreen(
                isInBottomSheet: true,
                scrollController: scrollController,
              ),
            );
          },
        );
      },
    );
  }

  static void showTimeMachineDialog(
    BuildContext context, {
    required CommentsCubit commentsCubit,
    required Comment comment,
  }) {
    final Size size = MediaQuery.of(context).size;
    final DeviceScreenType deviceType = getDeviceType(size);
    final TranslationCubit? translationCubit = context
        .read<TranslationCubit?>();
    commentsCubit.prepareTimeMachineTranslations(comment);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) {
        return MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<CommentsCubit>.value(value: commentsCubit),
            if (translationCubit != null)
              BlocProvider<TranslationCubit>.value(value: translationCubit),
          ],
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.9,
            maxChildSize: 0.9,
            minChildSize: 0.7,
            builder: (BuildContext context, ScrollController scrollController) {
              return TimeMachineDialog(
                comment: comment,
                commentsCubit: commentsCubit,
                deviceType: deviceType,
                scrollController: scrollController,
              );
            },
          ),
        );
      },
    ).whenComplete(commentsCubit.clearTimeMachineTranslations);
  }

  static void showAbortDownloadDialog([BuildContext? context]) {
    context ??= navigatorKey.currentContext;
    if (context == null) return;
    showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Abort downloading?'.i18n),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () => context.pop(false),
              child: Text('No'.i18n),
            ),
            TextButton(
              onPressed: () => context.pop(true),
              child: Text('Yes'.i18n),
            ),
          ],
        );
      },
    ).then((bool? abortDownloading) {
      if (abortDownloading ?? false) {
        WakelockPlus.enable();

        if (context != null && context.mounted) {
          context.read<StoriesBloc>().add(StoriesCancelDownload());
        }
      }
    });
  }

  static void showDownloadCompletedDialog([BuildContext? context]) {
    HapticFeedbackUtils.success();
    context ??= navigatorKey.currentContext;
    if (context == null) return;
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Download completed'.i18n),
          actions: <Widget>[
            TextButton(onPressed: context.pop, child: Text('Noooice!'.i18n)),
          ],
        );
      },
    );
  }
}
