import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';
import 'package:visibility_detector/visibility_detector.dart';

class StoriesListView extends StatefulWidget {
  const StoriesListView({
    required this.storyType,
    required this.header,
    required this.onStoryTapped,
    super.key,
  });

  final StoryType storyType;
  final Widget header;
  final ValueChanged<Story> onStoryTapped;

  @override
  State<StoriesListView> createState() => _StoriesListViewState();
}

class _StoriesListViewState extends State<StoriesListView>
    with ItemActionMixin {
  final RefreshController refreshController = RefreshController();

  @override
  void dispose() {
    super.dispose();
    refreshController.dispose();
  }

  bool _shouldRebuild(StoriesState previous, StoriesState current) {
    final StoryType type = widget.storyType;
    final List<Story>? stories = current.storiesByType[type];

    // StoriesState replaces only the changed feed's list, even on a refresh
    // that returns the same number of stories.
    if (!identical(previous.storiesByType[type], stories) ||
        previous.statusByType[type] != current.statusByType[type] ||
        previous.currentPageByType[type] != current.currentPageByType[type] ||
        previous.exhaustedTypes.contains(type) !=
            current.exhaustedTypes.contains(type) ||
        previous.isOfflineReading != current.isOfflineReading) {
      return true;
    }

    // Read status is shared across feeds. A story read elsewhere can also
    // appear in this list.
    final Set<int> before = previous.readStoriesIds;
    final Set<int> after = current.readStoriesIds;
    if (stories == null ||
        identical(before, after) ||
        (before.isEmpty && after.isEmpty)) {
      return false;
    }
    return stories.any(
      (Story story) => before.contains(story.id) != after.contains(story.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final HideCubit hideCubit = context.watch<HideCubit>();
    final StoryType storyType = widget.storyType;
    final Widget header = widget.header;
    final ValueChanged<Story> onStoryTapped = widget.onStoryTapped;

    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          (
            previous.isHideInsteadOfMarkingGrayEnabled,
            previous.isMarkReadStoriesEnabled,
            previous.isRichStoryTileEnabled,
            previous.isMetadataEnabled,
            previous.isManualPaginationEnabled,
            previous.isDividerEnabled,
            previous.isPreviewImageLeftAligned,
          ) !=
          (
            current.isHideInsteadOfMarkingGrayEnabled,
            current.isMarkReadStoriesEnabled,
            current.isRichStoryTileEnabled,
            current.isMetadataEnabled,
            current.isManualPaginationEnabled,
            current.isDividerEnabled,
            current.isPreviewImageLeftAligned,
          ),
      builder: (BuildContext context, PreferenceState preferenceState) {
        return BlocConsumer<StoriesBloc, StoriesState>(
          listenWhen: (StoriesState previous, StoriesState current) =>
              previous.statusByType[storyType] !=
              current.statusByType[storyType],
          listener: (BuildContext context, StoriesState state) {
            if (state.statusByType[storyType] == Status.success) {
              refreshController.refreshCompleted(resetFooterState: true);
              if (state.exhaustedTypes.contains(storyType)) {
                refreshController.loadNoData();
              } else {
                refreshController.loadComplete();
              }
            } else if (state.statusByType[storyType] == Status.failure) {
              refreshController
                ..refreshFailed()
                ..loadFailed();
            }
          },
          buildWhen: _shouldRebuild,
          builder: (BuildContext context, StoriesState state) {
            if (state.statusByType[storyType] == Status.failure &&
                (state.storiesByType[storyType]?.isEmpty ?? true)) {
              return Center(
                child: TextButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: Text('Retry'.i18n),
                  onPressed: () => context.read<StoriesBloc>().add(
                    StoriesRefresh(type: storyType),
                  ),
                ),
              );
            }
            return ItemsListView<Story>(
              shouldShowDivider: preferenceState.isDividerEnabled,
              shouldShowOfflineBanner: true,
              shouldMarkReadStories: preferenceState.isMarkReadStoriesEnabled,
              shouldShowWebPreviewOnStoryTile:
                  preferenceState.isRichStoryTileEnabled,
              shouldShowMetadataOnStoryTile: preferenceState.isMetadataEnabled,
              shouldShowPreviewImage:
                  preferenceState.isStoryTilePreviewImageEnabled,
              shouldShowFavicon: preferenceState.isFaviconEnabled,
              shouldShowUrl: preferenceState.isUrlEnabled,
              isExpandedTileEnabled: preferenceState.isExpandedTileEnabled,
              isIndexedStoryTileEnabled:
                  preferenceState.isIndexedStoryTileEnabled,
              isHideInsteadOfMarkingGrayEnabled:
                  preferenceState.isHideInsteadOfMarkingGrayEnabled,
              isPreviewImageLeftAligned:
                  preferenceState.isPreviewImageLeftAligned,
              refreshController: refreshController,
              items: state.storiesByType[storyType] ?? const <Story>[],
              onRefresh: () {
                HapticFeedbackUtils.light();

                if (state.statusByType[storyType] != Status.inProgress) {
                  context.read<StoriesBloc>().add(
                    StoriesRefresh(type: storyType),
                  );
                } else {
                  refreshController
                    ..refreshCompleted(resetFooterState: true)
                    ..loadComplete();
                }

                context.read<PinCubit>().refresh();
              },
              onLoadMore: () {
                if (state.exhaustedTypes.contains(storyType)) {
                  refreshController.loadNoData();
                } else if (preferenceState.isManualPaginationEnabled) {
                  refreshController
                    ..refreshCompleted(resetFooterState: true)
                    ..loadComplete();
                } else {
                  loadMoreStories();
                }
              },
              onTap: onStoryTapped,
              onPinned: pinStory,
              header: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (state.isOfflineReading)
                    const SizedBox.shrink()
                  else
                    header,
                  if (preferenceState.isHackerNewsThemeEnabled) SizedBoxes.pt12,
                ],
              ),
              loadStyle: LoadStyle.HideAlways,
              footer:
                  preferenceState.isManualPaginationEnabled &&
                      !state.exhaustedTypes.contains(storyType) &&
                      (state.statusByType[storyType] == Status.success ||
                          state.statusByType[storyType] == Status.failure)
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: Dimens.pt48,
                          right: Dimens.pt48,
                          top: Dimens.pt36,
                          bottom: Dimens.pt12,
                        ),
                        child: OutlinedButton(
                          onPressed: loadMoreStories,
                          style: ButtonStyle(
                            minimumSize: WidgetStateProperty.all(
                              const Size(double.infinity, Dimens.pt48),
                            ),
                            foregroundColor: WidgetStateColor.resolveWith(
                              (_) => Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          child: Text(
                            'Load Page {page}'.i18nWith(<String, Object>{
                              'page':
                                  (state.currentPageByType[widget.storyType] ??
                                      0) +
                                  1,
                            }),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
              onMoreTapped: onMoreTapped,
              itemBuilder: (Widget child, Story story) {
                if (story.hidden || hideCubit.isHidden(story.id)) {
                  return const SizedBox.shrink();
                }
                return Slidable(
                  key: ValueKey<Story>(story),
                  enabled: !preferenceState.isSwipeGestureEnabled,
                  startActionPane: ActionPane(
                    motion: const BehindMotion(),
                    children: <Widget>[
                      CustomSlidableAction(
                        onPressed: (_) {
                          HapticFeedbackUtils.light();
                          pinStory(story);
                        },
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.primaryContainer,
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimaryContainer,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            if (preferenceState.isRichStoryTileEnabled)
                              const Icon(
                                Icons.push_pin_outlined,
                                size: Dimens.pt24,
                              ),
                            if (!preferenceState.isRichStoryTileEnabled)
                              Text(
                                'Pin'.i18n,
                                style: TextStyle(
                                  fontFamily: Theme.of(
                                    context,
                                  ).textTheme.bodyMedium?.fontFamily,
                                ),
                              ),
                          ],
                        ),
                      ),
                      CustomSlidableAction(
                        onPressed: (_) => onMoreTapped(story, context.rect),
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.primaryContainer,
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimaryContainer,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            if (preferenceState.isRichStoryTileEnabled)
                              const Icon(Icons.more_horiz, size: Dimens.pt24),
                            if (!preferenceState.isRichStoryTileEnabled)
                              Text(
                                'More'.i18n,
                                style: TextStyle(
                                  fontFamily: Theme.of(
                                    context,
                                  ).textTheme.bodyMedium?.fontFamily,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  endActionPane: ActionPane(
                    motion: const BehindMotion(),
                    dismissible: DismissiblePane(
                      closeOnCancel: true,
                      confirmDismiss: () async {
                        mark(story);
                        return false;
                      },
                      onDismissed: () {},
                    ),
                    children: <Widget>[
                      CustomSlidableAction(
                        onPressed: (_) => mark(story),
                        backgroundColor:
                            preferenceState.isHideInsteadOfMarkingGrayEnabled ||
                                preferenceState.isMarkReadStoriesEnabled
                            ? Theme.of(context).colorScheme.primaryContainer
                            : Palette.grey,
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimaryContainer,
                        child: preferenceState.isHideInsteadOfMarkingGrayEnabled
                            ? const Icon(Icons.delete_sweep, size: Dimens.pt24)
                            : Icon(
                                state.readStoriesIds.contains(story.id)
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                size: Dimens.pt24,
                              ),
                      ),
                    ],
                  ),
                  child: OptionalWrapper(
                    enabled:
                        context
                            .read<PreferenceCubit>()
                            .state
                            .storyMarkingMode
                            .shouldDetectScrollingPast &&
                        !context.read<StoriesBloc>().hasRead(story),
                    wrapper: (Widget child) => VisibilityDetector(
                      key: ValueKey<int>(story.id),
                      onVisibilityChanged: (VisibilityInfo info) {
                        if (info.visibleFraction == 0 &&
                            mounted &&
                            refreshController.position?.userScrollDirection ==
                                ScrollDirection.reverse &&
                            !state.readStoriesIds.contains(story.id)) {
                          context.read<StoriesBloc>().add(
                            StoryRead(story: story),
                          );
                        }
                      },
                      child: child,
                    ),
                    child: child,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void pinStory(Story story) {
    context.read<PinCubit>().pinItem(
      story,
      onDone: () => context.showPinSnackBar(isPinned: true),
    );
  }

  void mark(Story story) {
    HapticFeedbackUtils.light();
    final StoriesBloc storiesBloc = context.read<StoriesBloc>();
    final HideCubit hideCubit = context.read<HideCubit>();

    final bool isHideInsteadOfMarkingGrayEnabled = context
        .read<PreferenceCubit>()
        .state
        .isHideInsteadOfMarkingGrayEnabled;

    if (isHideInsteadOfMarkingGrayEnabled) {
      hideCubit.hide(story.id);
      return;
    }

    final bool markReadStoriesEnabled = context
        .read<PreferenceCubit>()
        .state
        .isMarkReadStoriesEnabled;
    if (markReadStoriesEnabled) {
      if (storiesBloc.state.readStoriesIds.contains(story.id)) {
        storiesBloc.add(StoryUnread(story: story));
      } else {
        storiesBloc.add(StoryRead(story: story));
      }
    } else {
      context.showSnackBar(content: 'Read story marking is disabled.'.i18n);
    }
  }

  void loadMoreStories() =>
      context.read<StoriesBloc>().add(StoriesLoadMore(type: widget.storyType));
}
