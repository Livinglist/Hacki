import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/models/models.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/screens/widgets/item_menu_sheet.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class MorePopupMenu extends StatelessWidget {
  const MorePopupMenu({
    required this.item,
    required this.isBlocked,
    required this.onLoginTapped,
    this.onSearchInThreadTapped,
    this.onReplyTapped,
    this.onViewInSeparateThreadTapped,
    super.key,
  });

  final Item item;
  final bool isBlocked;
  final VoidCallback onLoginTapped;
  final VoidCallback? onSearchInThreadTapped;
  final VoidCallback? onReplyTapped;
  final VoidCallback? onViewInSeparateThreadTapped;

  /// Shows the actions available for this item and the active account.
  @override
  Widget build(BuildContext context) {
    final bool flagged = context.select(
      (AuthBloc bloc) => bloc.state.flaggedItemIds.contains(item.id),
    );
    // Keep Unvouch available on restored items and react to thread updates.
    final bool vouched = context.select(
      (AuthBloc bloc) => bloc.state.vouchedItemIds.contains(item.id),
    );
    return BlocProvider<VoteCubit>(
      create: (BuildContext context) =>
          VoteCubit(item: item, authBloc: context.read<AuthBloc>()),
      child: BlocConsumer<VoteCubit, VoteState>(
        listenWhen: (VoteState previous, VoteState current) {
          return previous.status != current.status;
        },
        listener: (BuildContext context, VoteState voteState) {
          if (voteState.status == VoteStatus.submitted) {
            context.showSnackBar(content: SnackBarMessages.voteSubmitted);
          } else if (voteState.status == VoteStatus.canceled) {
            context.showSnackBar(content: SnackBarMessages.voteCanceled);
          } else if (voteState.status == VoteStatus.failure) {
            context.showErrorSnackBar();
          } else if (voteState.status ==
              VoteStatus.failureKarmaBelowThreshold) {
            context.showSnackBar(content: SnackBarMessages.karmalyBroke);
          } else if (voteState.status == VoteStatus.failureNotLoggedIn) {
            context.showSnackBar(
              content: SnackBarMessages.notLoggedInNoVoting,
              persist: false,
              action: onLoginTapped,
              label: 'Log in'.i18n,
            );
          } else if (voteState.status == VoteStatus.failureBeHumble) {
            context.showSnackBar(
              content: SnackBarMessages.noVotingOnYourOwnComment,
            );
          }

          context.pop(MenuAction.upvote);
        },
        builder: (BuildContext context, VoteState voteState) {
          final bool upvoted = voteState.vote == Vote.up;
          final bool downvoted = voteState.vote == Vote.down;
          return BlocBuilder<PreferenceCubit, PreferenceState>(
            builder: (BuildContext context, PreferenceState preferenceState) {
              final Map<ItemMenuAction, Widget>
              actions = <ItemMenuAction, Widget>{
                ItemMenuAction.viewProfile: BlocProvider<UserCubit>(
                  create: (BuildContext context) =>
                      UserCubit()..init(userId: item.by),
                  child: BlocBuilder<UserCubit, UserState>(
                    builder: (BuildContext context, UserState state) {
                      return Semantics(
                        excludeSemantics: state.status == Status.inProgress,
                        child: ListTile(
                          leading: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              AnimatedCrossFade(
                                alignment: Alignment.center,
                                duration: AppDurations.ms300,
                                crossFadeState: state.status.isLoading
                                    ? CrossFadeState.showFirst
                                    : CrossFadeState.showSecond,
                                firstChild: const Icon(
                                  Icons.account_circle_outlined,
                                ),
                                secondChild: const Icon(Icons.account_circle),
                              ),
                            ],
                          ),
                          title: Text(item.by),
                          subtitle: Text(state.user.description),
                          onTap: () {
                            context.pop();
                            final double fontSize = context
                                .read<PreferenceCubit>()
                                .state
                                .fontSize
                                .fontSize;
                            showDialog<void>(
                              context: context,
                              builder: (BuildContext context) {
                                return AlertDialog(
                                  semanticLabel: 'About {username}. {about}'
                                      .i18nWith(<String, Object>{
                                        'username': state.user.id,
                                        'about': state.user.about,
                                      }),
                                  title: Text(
                                    'About {username}'.i18nWith(
                                      <String, Object>{
                                        'username': state.user.id,
                                      },
                                    ),
                                  ),
                                  content: state.user.about.isEmpty
                                      ? Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: <Widget>[
                                            Text(
                                              'empty'.i18n,
                                              style: const TextStyle(
                                                color: Palette.grey,
                                              ),
                                            ),
                                          ],
                                        )
                                      : SelectableLinkify(
                                          text: HtmlUtils.parseHtml(
                                            state.user.about,
                                          ),
                                          style: TextStyle(fontSize: fontSize),
                                          linkStyle: TextStyle(
                                            fontSize: fontSize,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                          onOpen: (LinkableElement link) =>
                                              LinkUtils.launch(
                                                link.url,
                                                context,
                                              ),
                                          semanticsLabel: state.user.about,
                                        ),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () {
                                        context.pop();
                                        onSearchUserTapped(context);
                                      },
                                      child: Text('Search'.i18n),
                                    ),
                                    TextButton(
                                      onPressed: context.pop,
                                      child: Text('Okay'.i18n),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
                ItemMenuAction.searchOnHackerNews: ListTile(
                  leading: const Icon(Icons.search),
                  title: Text('Search on HN'.i18n),
                  onTap: () {
                    context.pop();
                    onSearchUserTapped(context);
                  },
                ),
                if (onSearchInThreadTapped != null)
                  ItemMenuAction.searchInThread: ListTile(
                    leading: const Icon(Icons.manage_search),
                    title: Text('Search in thread'.i18n),
                    onTap: onSearchInThreadTapped,
                  ),
                if (onReplyTapped != null && !item.dead)
                  ItemMenuAction.reply: ListTile(
                    leading: const Icon(Icons.message),
                    title: Text('Reply'.i18n),
                    onTap: () {
                      context.pop();
                      onReplyTapped?.call();
                    },
                  ),
                // A dead item cannot receive votes or new flags.
                if (!item.dead)
                  ItemMenuAction.upvote: ListTile(
                    leading: Icon(
                      upvoted
                          ? Icons.thumb_up_rounded
                          : Icons.thumb_up_off_alt_outlined,
                      color: upvoted
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(
                      upvoted ? 'Upvoted'.i18n : 'Upvote'.i18n,
                      style: upvoted
                          ? TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                    ),
                    subtitle: item is Story
                        ? Text(item.score.toString())
                        : null,
                    onTap: context.read<VoteCubit>().upvote,
                  ),
                if (!item.dead)
                  ItemMenuAction.downvote: ListTile(
                    leading: Icon(
                      downvoted
                          ? Icons.thumb_down_rounded
                          : Icons.thumb_down_off_alt_outlined,
                      color: downvoted
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(
                      downvoted ? 'Downvoted'.i18n : 'Downvote'.i18n,
                      style: downvoted
                          ? TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                    ),
                    onTap: context.read<VoteCubit>().downvote,
                  ),
                ItemMenuAction.favorite: BlocBuilder<FavCubit, FavState>(
                  builder: (BuildContext context, FavState state) {
                    final bool isFav = state.favIds.contains(item.id);
                    return ListTile(
                      leading: Icon(
                        isFav ? Icons.favorite : Icons.favorite_border,
                        color: isFav
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      title: Text(isFav ? 'Unfavorite'.i18n : 'Favorite'.i18n),
                      onTap: () => context.pop(MenuAction.fav),
                    );
                  },
                ),
                ItemMenuAction.share: ListTile(
                  leading: const Icon(FeatherIcons.share),
                  title: Text('Share'.i18n),
                  onTap: () => context.pop(MenuAction.share),
                ),
                if (!item.deleted && (item.dead || vouched))
                  ItemMenuAction.vouch: ListTile(
                    leading: Icon(
                      ItemMenuAction.vouch.icon,
                      color: vouched
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(vouched ? 'Unvouch'.i18n : 'Vouch'.i18n),
                    onTap: () => context.pop(
                      vouched ? MenuAction.unvouch : MenuAction.vouch,
                    ),
                  ),
                if (!item.dead || flagged)
                  ItemMenuAction.flag: ListTile(
                    leading: Icon(
                      ItemMenuAction.flag.icon,
                      color: flagged
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(flagged ? 'Unflag'.i18n : 'Flag'.i18n),
                    onTap: () => context.pop(MenuAction.flag),
                  ),
                ItemMenuAction.block: ListTile(
                  leading: Icon(
                    isBlocked ? Icons.visibility : Icons.visibility_off,
                  ),
                  title: Text(isBlocked ? 'Unblock'.i18n : 'Block'.i18n),
                  onTap: () => context.pop(MenuAction.block),
                ),
                if (onViewInSeparateThreadTapped != null && item is Comment)
                  ItemMenuAction.viewInSeparateThread: ListTile(
                    leading: const Icon(Icons.list),
                    title: Text('View in separate thread'.i18n),
                    onTap: () {
                      context.pop();
                      onViewInSeparateThreadTapped?.call();
                    },
                  ),
                ItemMenuAction.viewInBrowser: ListTile(
                  leading: const Icon(Icons.open_in_browser),
                  title: Text('View in browser'.i18n),
                  onTap: () {
                    context.pop();
                    final String url =
                        '${Constants.hackerNewsItemLinkPrefix}${item.id}';
                    LinkUtils.launch(
                      url,
                      context,
                      shouldUseHackiForHnLink: false,
                    );
                  },
                ),
              };
              return ItemMenuSheet(
                enabledActions: preferenceState.enabledItemMenuActions,
                actions: actions,
                onCancel: () => context.pop(MenuAction.cancel),
              );
            },
          );
        },
      ),
    );
  }

  void onSearchUserTapped(BuildContext context) {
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
              create: (_) =>
                  SearchCubit()..addFilter(PostedByFilter(author: item.by)),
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
}
