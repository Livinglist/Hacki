import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/context_extension.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

class ItemsListView<T extends Item> extends StatelessWidget {
  const ItemsListView({
    required this.shouldShowWebPreviewOnStoryTile,
    required this.shouldShowMetadataOnStoryTile,
    required this.shouldShowPreviewImage,
    required this.shouldShowFavicon,
    required this.shouldShowUrl,
    required this.items,
    required this.onTap,
    required this.refreshController,
    this.shouldShowDivider = false,
    super.key,
    this.shouldShowAuthor = true,
    this.shouldUseMinimalTileForStory = false,
    this.shouldEnablePullDown = true,
    this.shouldMarkReadStories = false,
    this.shouldShowOfflineBanner = false,
    this.isExpandedTileEnabled = false,
    this.isIndexedStoryTileEnabled = false,
    this.isHideInsteadOfMarkingGrayEnabled = false,
    this.isPreviewImageLeftAligned = false,
    this.loadStyle = LoadStyle.ShowWhenLoading,
    this.onRefresh,
    this.onLoadMore,
    this.onPinned,
    this.header,
    this.footer,
    this.onMoreTapped,
    this.itemBuilder,
  });

  final bool shouldShowAuthor;
  final bool shouldShowDivider;
  final bool shouldUseMinimalTileForStory;
  final bool shouldShowWebPreviewOnStoryTile;
  final bool shouldShowMetadataOnStoryTile;
  final bool shouldShowFavicon;
  final bool shouldShowPreviewImage;
  final bool shouldShowUrl;
  final bool shouldEnablePullDown;
  final bool shouldMarkReadStories;
  final bool shouldShowOfflineBanner;
  final bool isExpandedTileEnabled;
  final bool isIndexedStoryTileEnabled;
  final bool isPreviewImageLeftAligned;
  final bool isHideInsteadOfMarkingGrayEnabled;

  final LoadStyle loadStyle;
  final List<T> items;
  final Widget? header;
  final Widget? footer;
  final RefreshController refreshController;

  final VoidCallback? onRefresh;
  final VoidCallback? onLoadMore;
  final ValueChanged<Story>? onPinned;
  final void Function(T) onTap;
  final Widget Function(Widget child, T item)? itemBuilder;

  /// Used for home screen.
  final void Function(Story, Rect?)? onMoreTapped;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    final ListView child = ListView(
      children: <Widget>[
        if (shouldShowOfflineBanner)
          const OfflineBanner(shouldShowExitButton: true),
        if (header != null) header!,
        ...List<int>.generate(items.length, (int i) => i)
            .map((int index) {
              final T e = items.elementAt(index);
              if (e is Story) {
                final bool hasRead = context.read<StoriesBloc>().hasRead(e);
                final bool swipeGestureEnabled = context
                    .read<PreferenceCubit>()
                    .state
                    .isSwipeGestureEnabled;

                return <Widget>[
                  if (shouldShowDivider && items.first.id != e.id)
                    Padding(
                      padding: EdgeInsetsGeometry.only(
                        bottom: shouldShowWebPreviewOnStoryTile
                            ? Dimens.pt8
                            : Dimens.zero,
                      ),
                      child: const Divider(height: Dimens.zero),
                    )
                  else if (context.read<SplitViewCubit>().state.enabled)
                    const Divider(
                      height: Dimens.pt6,
                      color: Palette.transparent,
                    ),
                  if (shouldUseMinimalTileForStory)
                    FadeIn(
                      child: InkWell(
                        enableFeedback: false,
                        onTap: () => onTap(e),

                        /// If swipe gesture is enabled on home screen, use
                        /// long press instead of slide action to trigger
                        /// the action menu.
                        onLongPress: swipeGestureEnabled
                            ? () => onMoreTapped?.call(e, context.rect)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            top: Dimens.pt8,
                            bottom: Dimens.pt8,
                            left: Dimens.pt12,
                            right: Dimens.pt6,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Text(
                                    shouldShowAuthor
                                        ? 'by {author} {time}'.i18nWith(
                                            <String, Object>{
                                              'author': e.by,
                                              'time': e.timeAgo,
                                            },
                                          )
                                        : e.timeAgo,
                                    style: TextStyle(
                                      color: Theme.of(context).metadataColor,
                                    ),
                                  ),
                                  const SizedBox(width: Dimens.pt12),
                                ],
                              ),
                              Linkify(
                                text: e.title,
                                maxLines: 4,
                                style: const TextStyle(
                                  fontSize: TextDimens.pt16,
                                ),
                                linkStyle: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                onOpen: (LinkableElement link) =>
                                    LinkUtils.launch(link.url, context),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else ...<Widget>[
                    GestureDetector(
                      /// If swipe gesture is enabled on home screen, use
                      /// long press instead of slide action to trigger
                      /// the action menu.
                      onLongPress: swipeGestureEnabled
                          ? () => onMoreTapped?.call(e, context.rect)
                          : null,
                      child: FadeIn(
                        child: StoryTile(
                          key: ValueKey<int>(e.id),
                          story: e,
                          onTap: () => onTap(e),
                          index: index,
                          shouldShowWebPreview: shouldShowWebPreviewOnStoryTile,
                          shouldShowMetadata: shouldShowMetadataOnStoryTile,
                          shouldShowUrl: shouldShowUrl,
                          shouldShowFavicon: shouldShowFavicon,
                          shouldShowPreviewImage: shouldShowPreviewImage,
                          isExpandedTileEnabled: isExpandedTileEnabled,
                          isIndexedStoryTileEnabled: isIndexedStoryTileEnabled,
                          isImageLeftAligned: isPreviewImageLeftAligned,
                          hasRead: shouldMarkReadStories && hasRead,
                        ),
                      ),
                    ),
                    if (shouldShowDivider && shouldShowWebPreviewOnStoryTile)
                      const SizedBox(height: Dimens.pt8),
                  ],
                ];
              } else if (e is Comment) {
                return <Widget>[
                  FadeIn(
                    child: InkWell(
                      onTap: () => onTap(e),
                      child: Padding(
                        padding: const EdgeInsets.only(
                          top: Dimens.pt8,
                          bottom: Dimens.pt8,
                          left: Dimens.pt12,
                          right: Dimens.pt6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (e.deleted)
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    top: Dimens.pt6,
                                  ),
                                  child: Text(
                                    'deleted'.i18n,
                                    style: const TextStyle(color: Palette.grey),
                                  ),
                                ),
                              ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Text(
                                      shouldShowAuthor
                                          ? 'by {author} {time}'.i18nWith(
                                              <String, Object>{
                                                'author': e.by,
                                                'time': e.timeAgo,
                                              },
                                            )
                                          : e.timeAgo,
                                      style: TextStyle(
                                        color: Theme.of(context).metadataColor,
                                      ),
                                    ),
                                    const SizedBox(width: Dimens.pt12),
                                  ],
                                ),
                                Linkify(
                                  text: e.text,
                                  maxLines: 4,
                                  style: const TextStyle(
                                    fontSize: TextDimens.pt16,
                                  ),
                                  linkStyle: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  onOpen: (LinkableElement link) =>
                                      LinkUtils.launch(link.url, context),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: Dimens.zero),
                ];
              }

              return <Widget>[Container()];
            })
            .mapIndexed(
              (int index, List<Widget> e) => itemBuilder == null
                  ? Column(children: e)
                  : itemBuilder!(Column(children: e), items.elementAt(index)),
            ),
        if (footer != null) footer!,
        const SizedBox(height: Dimens.pt40),
      ],
    );

    return SmartRefresher(
      enablePullUp: true,
      enablePullDown: shouldEnablePullDown,
      header: WaterDropMaterialHeader(
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        color: Theme.of(context).colorScheme.onPrimaryContainer,
      ),
      footer: CustomFooter(
        loadStyle: loadStyle,
        builder: (BuildContext context, LoadStatus? mode) {
          L10n.watch(context);
          const double height = 55;
          late final Widget body;

          if (mode == LoadStatus.loading) {
            body = const CustomCircularProgressIndicator();
          } else if (mode == LoadStatus.failed) {
            body = Text('loading failed.'.i18n);
          } else {
            body = const SizedBox.shrink();
          }
          return SizedBox(
            height: height,
            child: Center(child: body),
          );
        },
      ),
      controller: refreshController,
      onRefresh: onRefresh,
      onLoading: onLoadMore,
      child: child,
    );
  }
}
