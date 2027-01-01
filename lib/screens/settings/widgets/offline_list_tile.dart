import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/dialog_proxy.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class OfflineListTile extends StatelessWidget {
  const OfflineListTile({super.key});

  @override
  Widget build(BuildContext context) {
    final bool hasStories = context.select(
      (PreferenceCubit preferences) =>
          preferences.state.tabs.any((StoryType tab) => tab.isStoryList),
    );
    return BlocConsumer<StoriesBloc, StoriesState>(
      listenWhen: (StoriesState previous, StoriesState current) =>
          previous.downloadStatus != current.downloadStatus,
      listener: (BuildContext context, StoriesState state) {
        if (state.downloadStatus == StoriesDownloadStatus.failure ||
            state.downloadStatus == StoriesDownloadStatus.finished) {
          WakelockPlus.disable();
        }
      },
      buildWhen: (StoriesState previous, StoriesState current) =>
          previous.downloadStatus != current.downloadStatus ||
          previous.storiesDownloaded != current.storiesDownloaded ||
          previous.storiesToBeDownloaded != current.storiesToBeDownloaded ||
          previous.downloadTimestamp != current.downloadTimestamp,
      builder: (BuildContext context, StoriesState state) {
        final bool downloading =
            state.downloadStatus == StoriesDownloadStatus.downloading;
        // A comment-only layout has nothing to download. Keep the cancel
        // action available if the user changes tabs during a download.
        if (!downloading && !hasStories) return const SizedBox.shrink();
        final bool downloaded =
            state.downloadStatus == StoriesDownloadStatus.finished;

        final Widget trailingWidget = () {
          if (downloading) {
            return const SizedBox(
              height: Dimens.pt24,
              width: Dimens.pt24,
              child: CustomCircularProgressIndicator(),
            );
          } else if (downloaded) {
            return Icon(
              Icons.check_circle,
              color: Theme.of(context).colorScheme.primary,
            );
          }
          return Icon(
            Icons.download,
            color: Theme.of(context).colorScheme.primary,
          );
        }();

        return ListTile(
          title: Text(() {
            if (downloading) {
              return 'Downloading stories ({downloaded}/{total})'
                  .i18nWith(<String, Object>{
                    'downloaded': state.storiesDownloaded,
                    'total': state.storiesToBeDownloaded,
                  });
            } else if (state.storiesDownloaded != 0) {
              return '{count, plural, one{1 story downloaded.} '
                      'other{{count} stories downloaded.}}'
                  .i18nWith(<String, Object>{'count': state.storiesDownloaded});
            }
            return 'Download Stories'.i18n;
          }()),
          subtitle: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Download latest stories that have at '
                        'least one comment for offline reading. '
                        '(Please keep Hacki in the foreground '
                        'while downloading.)'
                    .i18n,
              ),
              if (state.downloadStatus != StoriesDownloadStatus.downloading &&
                  state.downloadTimestamp != null)
                Text(
                  'Last downloaded at {dateTime}'.i18nWith(<String, Object>{
                    'dateTime': state.downloadDateTime!,
                  }),
                  style: TextStyle(
                    fontSize: TextDimens.pt12,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withAlpha(160),
                  ),
                ),
            ],
          ),
          trailing: trailingWidget,
          isThreeLine: true,
          onTap: () {
            if (state.downloadStatus == StoriesDownloadStatus.downloading) {
              DialogProxy.showAbortDownloadDialog(context);
            } else {
              context.read<StoriesBloc>().add(ClearMaxOfflineStoriesCount());
              Connectivity().checkConnectivity().then((
                List<ConnectivityResult> res,
              ) {
                if (!res.contains(ConnectivityResult.none) && context.mounted) {
                  showModalBottomSheet<void>(
                    context: context,
                    builder: (BuildContext context) {
                      return SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SizedBoxes.pt12,
                            Text(
                              'How many stories do you '
                                      'want to download?'
                                  .i18n,
                            ),
                            for (final MaxOfflineStoriesCount count
                                in MaxOfflineStoriesCount.values)
                              ListTile(
                                title: Text(count.label),
                                onTap: () {
                                  HapticFeedbackUtils.selection();

                                  context.pop();
                                  final StoriesBloc storiesBloc =
                                      context.read<StoriesBloc>()..add(
                                        UpdateMaxOfflineStoriesCount(
                                          count: count,
                                        ),
                                      );
                                  showConfirmationDialog(context, storiesBloc);
                                },
                              ),
                          ],
                        ),
                      );
                    },
                  );
                }
              });
            }
          },
        );
      },
    );
  }

  void showConfirmationDialog(BuildContext context, StoriesBloc storiesBloc) {
    showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Download web pages as well?'.i18n),
          content: Text('It will take longer time.'.i18n),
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
    ).then((bool? includeWebPage) {
      if (includeWebPage != null) {
        WakelockPlus.enable();

        storiesBloc.add(StoriesDownload(includingWebPage: includeWebPage));
      }
    });
  }
}
