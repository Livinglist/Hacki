import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/stories/stories_bloc.dart';
import 'package:hacki/config/router.dart';
import 'package:hacki/cubits/comments/comments_cubit.dart';
import 'package:hacki/cubits/search/search_cubit.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/item/item.dart';
import 'package:hacki/screens/item/widgets/time_machine_dialog.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

abstract final class DialogProxy {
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
            return TimeMachineDialog(
              comment: comment,
              commentsCubit: commentsCubit,
              deviceType: deviceType,
              scrollController: scrollController,
            );
          },
        );
      },
    );
  }

  static void showAbortDownloadDialog([BuildContext? context]) {
    context ??= navigatorKey.currentContext;
    if (context == null) return;
    showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(context.l10n.modelAuxAbortDownload),
        actions: <Widget>[
          TextButton(
            onPressed: () => context.pop(),
            child: Text(context.l10n.modelAuxCancel),
          ),
          TextButton(
            onPressed: () => context.pop(false),
            child: Text(context.l10n.modelAuxNo),
          ),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text(context.l10n.modelAuxYes),
          ),
        ],
      ),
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
      builder: (BuildContext context) => AlertDialog(
        title: Text(context.l10n.modelAuxDownloadCompleted),
        actions: <Widget>[
          TextButton(
            onPressed: context.pop,
            child: Text(context.l10n.modelAuxDownloadNice),
          ),
        ],
      ),
    );
  }
}
