import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:hacki/blocs/auth/auth_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/profile/widgets/centered_message_view.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({
    required this.refreshController,
    required this.authState,
    required this.onItemTap,
    super.key,
  });

  final RefreshController refreshController;
  final AuthState authState;
  final void Function(Item) onItemTap;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<FavCubit, FavState>(
      listener: (BuildContext context, FavState favState) {
        if (favState.status == Status.success) {
          refreshController
            ..refreshCompleted()
            ..loadComplete();
        }
      },
      buildWhen: (FavState previous, FavState current) =>
          previous.favItems.length != current.favItems.length ||
          previous.isDisplayingStories != current.isDisplayingStories,
      builder: (BuildContext context, FavState favState) {
        Widget? header() => Column(
          children: <Widget>[
            if (authState.isLoggedIn)
              BlocSelector<FavCubit, FavState, Status>(
                selector: (FavState state) => state.mergeStatus,
                builder: (BuildContext context, Status status) {
                  return TextButton(
                    onPressed: () => context.read<FavCubit>().merge(
                      onError: (AppException e) =>
                          context.showErrorSnackBar(e.message),
                      onSuccess: () => context.showSnackBar(
                        content: context.l10n.screenSyncCompleted,
                      ),
                    ),
                    child: status == Status.inProgress
                        ? const SizedBox(
                            height: Dimens.pt12,
                            width: Dimens.pt12,
                            child: CustomCircularProgressIndicator(
                              strokeWidth: Dimens.pt2,
                            ),
                          )
                        : Text(context.l10n.screenSyncFromHackerNews),
                  );
                },
              ),
            Row(
              children: <Widget>[
                const SizedBox(width: Dimens.pt12),
                CustomChip(
                  selected: favState.isDisplayingStories,
                  label: context.l10n.screenStory,
                  onSelected: (_) => context.read<FavCubit>().switchTab(),
                ),
                const SizedBox(width: Dimens.pt12),
                CustomChip(
                  selected: !favState.isDisplayingStories,
                  label: context.l10n.screenComment,
                  onSelected: (_) => context.read<FavCubit>().switchTab(),
                ),
              ],
            ),
          ],
        );

        if (favState.favItems.isEmpty && favState.status != Status.inProgress) {
          return Column(
            children: <Widget>[
              header() ?? const SizedBox.shrink(),
              CenteredMessageView(content: context.l10n.screenFavoritesEmpty),
            ],
          );
        } else {
          if (favState.isDisplayingStories && favState.favStories.isEmpty) {
            return Column(
              children: <Widget>[
                header() ?? const SizedBox.shrink(),
                CenteredMessageView(
                  content: context.l10n.screenNoFavoriteStory,
                ),
              ],
            );
          } else if (!favState.isDisplayingStories &&
              favState.favComments.isEmpty) {
            return Column(
              children: <Widget>[
                header() ?? const SizedBox.shrink(),
                CenteredMessageView(
                  content: context.l10n.screenNoFavoriteComment,
                ),
              ],
            );
          }
        }

        return BlocBuilder<PreferenceCubit, PreferenceState>(
          buildWhen: (PreferenceState previous, PreferenceState current) =>
              previous.isRichStoryTileEnabled !=
                  current.isRichStoryTileEnabled ||
              previous.isMetadataEnabled != current.isMetadataEnabled ||
              previous.isUrlEnabled != current.isUrlEnabled,
          builder: (BuildContext context, PreferenceState prefState) {
            return ItemsListView<Item>(
              shouldShowWebPreviewOnStoryTile: prefState.isRichStoryTileEnabled,
              shouldShowMetadataOnStoryTile: prefState.isMetadataEnabled,
              shouldShowPreviewImage: prefState.isStoryTilePreviewImageEnabled,
              shouldShowFavicon: prefState.isFaviconEnabled,
              shouldShowUrl: prefState.isUrlEnabled,
              shouldUseMinimalTileForStory: true,
              refreshController: refreshController,
              items: favState.isDisplayingStories
                  ? favState.favStories
                  : favState.favComments,
              onRefresh: () {
                HapticFeedbackUtils.light();
                context.read<FavCubit>().refresh();
              },
              onLoadMore: () {
                context.read<FavCubit>().loadMore();
              },
              onTap: onItemTap,
              header: header(),
              itemBuilder: (Widget child, Item item) {
                return Slidable(
                  dragStartBehavior: DragStartBehavior.start,
                  startActionPane: ActionPane(
                    motion: const BehindMotion(),
                    children: <Widget>[
                      CustomSlidableAction(
                        onPressed: (_) {
                          HapticFeedbackUtils.light();
                          context.read<FavCubit>().removeFav(item.id);
                        },
                        backgroundColor: Palette.red,
                        foregroundColor: Palette.white,
                        child: const Icon(Icons.close, size: Dimens.pt24),
                      ),
                    ],
                  ),
                  child: child,
                );
              },
            );
          },
        );
      },
    );
  }
}
