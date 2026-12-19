import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/item_screen.dart' show ItemScreenArgs;
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart' hide DateUtils;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class MainView extends StatelessWidget {
  const MainView({
    required this.scrollOffsetListener,
    required this.commentEditingController,
    required this.preferenceState,
    required this.splitViewEnabled,
    required this.onMoreTapped,
    required this.onShareTapped,
    required this.onStoryUrlTapped,
    required this.shouldMarkNewComment,
    required this.indentPadding,
    required this.indentLineWidth,
    required this.topPadding,
    super.key,
  });

  final ScrollOffsetListener scrollOffsetListener;
  final TextEditingController commentEditingController;
  final PreferenceState preferenceState;
  final bool splitViewEnabled;
  final bool shouldMarkNewComment;
  final void Function(Item item, Rect? rect) onMoreTapped;
  final Future<void> Function(Item item, Rect? rect) onShareTapped;
  final VoidCallback onStoryUrlTapped;
  final double indentPadding;
  final double indentLineWidth;
  final double topPadding;

  static const int _loadingIndicatorOpacityAnimationDuration = 300;

  @override
  Widget build(BuildContext context) {
    final AuthState authState = context.watch<AuthBloc>().state;
    final Widget threadView = Stack(
      children: <Widget>[
        Positioned.fill(
          child: BlocBuilder<CommentsCubit, CommentsState>(
            buildWhen: (CommentsState previous, CommentsState current) =>
                previous.item != current.item ||
                previous.comments != current.comments ||
                previous.status != current.status,
            builder: (BuildContext context, CommentsState state) {
              return RefreshIndicator(
                displacement: 200,
                color: Theme.of(context).colorScheme.primaryContainer,
                onRefresh: () async {
                  HapticFeedbackUtils.light();

                  if (context.read<StoriesBloc>().state.isOfflineReading ==
                          false &&
                      state.onlyShowTargetComment == false) {
                    unawaited(
                      context.read<CommentsCubit>().refresh(
                        onError: (AppException e) =>
                            context.showErrorSnackBar(e.message, e.error),
                      ),
                    );

                    if (state.item.isPoll) {
                      context.read<PollCubit>().refresh();
                    }
                  }
                },
                child: ScrollablePositionedList.builder(
                  physics: const ClampingScrollPhysics(),
                  itemScrollController: context
                      .read<CommentsCubit>()
                      .itemScrollController,
                  itemPositionsListener: context
                      .read<CommentsCubit>()
                      .itemPositionsListener,
                  itemCount: state.comments.length + 2,
                  scrollOffsetListener: scrollOffsetListener,
                  minCacheExtent: WidgetUtils.calculateCacheExtent(context),
                  itemBuilder: (BuildContext context, int index) {
                    Widget buildRow(int index) {
                      if (index == 0) {
                        return Material(
                          color: Theme.of(context).canvasColor,
                          child: Padding(
                            padding: EdgeInsets.only(top: topPadding),
                            child: _ParentItemSection(
                              state: state,
                              authState: authState,
                              preferenceState: preferenceState,
                              splitViewEnabled: splitViewEnabled,
                              onMoreTapped: onMoreTapped,
                              onSlideActionTapped:
                                  (Item item, SlideAction action) =>
                                      onSlideActionTapped(
                                        context,
                                        item,
                                        action,
                                      ),
                              onStoryUrlTapped: onStoryUrlTapped,
                            ),
                          ),
                        );
                      } else if (index == state.comments.length + 1) {
                        return Container(
                          color: Theme.of(context).canvasColor,
                          height:
                              MediaQuery.of(context).size.height -
                              MediaQuery.of(context).padding.top,
                          padding: const EdgeInsets.symmetric(
                            horizontal: Dimens.pt48,
                          ),
                          margin: EdgeInsets.only(
                            left: state.status == CommentsStatus.allLoaded
                                ? Dimens.zero
                                : indentLineWidth,
                          ),
                          child: state.status == CommentsStatus.allLoaded
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SizedBoxes.pt100,
                                    if (preferenceState.isEyeCandyEnabled)
                                      GestureDetector(
                                        onTap: () => unawaited(
                                          HapticFeedbackUtils.loadAndPlay(),
                                        ),
                                        child: Center(
                                          child: Padding(
                                            padding: const EdgeInsets.all(
                                              Dimens.pt24,
                                            ),
                                            child: FaIcon(
                                              FontAwesomeIcons.heartPulse,
                                              applyTextScaling: false,
                                              color: Theme.of(
                                                context,
                                              ).hintColor,
                                              size: Dimens.pt36,
                                            ),
                                          ),
                                        ),
                                      )
                                    else if (DateUtils.isMidnight)
                                      Text(
                                        'Time for bed'.i18n,
                                        style: TextStyle(
                                          color: Theme.of(context).hintColor,
                                          fontSize: TextDimens.pt10,
                                        ),
                                        textScaler: TextScaler.noScaling,
                                        textAlign: TextAlign.center,
                                      )
                                    else if (DateUtils.isTodayAnniversary)
                                      Text(
                                        'Hacki turns {years} today!'.i18nWith(
                                          <String, Object>{
                                            'years':
                                                DateUtils.yearsSinceFirstCommit,
                                          },
                                        ),
                                        style: TextStyle(
                                          color: Theme.of(context).hintColor,
                                          fontSize: TextDimens.pt10,
                                        ),
                                        textScaler: TextScaler.noScaling,
                                        textAlign: TextAlign.center,
                                      )
                                    else
                                      Text(
                                        Constants.happyFace,
                                        style: TextStyle(
                                          color: Theme.of(context).hintColor,
                                        ),
                                      ),
                                    SizedBoxes.pt36,
                                    Text(
                                      context.read<CommentsCubit>().currentTips,
                                      style: TextStyle(
                                        fontSize: TextDimens.pt10,
                                        color: Theme.of(context).hintColor,
                                      ),
                                      textScaler: TextScaler.noScaling,
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                )
                              : const SizedBox.shrink(),
                        );
                      }

                      index = index - 1;
                      final Comment comment = state.comments.elementAt(index);
                      final GlobalKey<State<StatefulWidget>>? key = context
                          .read<CommentsCubit>()
                          .globalKeys[comment.id];
                      if (comment.isHiddenByUser) {
                        return SizedBox.shrink(key: key);
                      } else {
                        return Padding(
                          key: key,
                          padding: EdgeInsets.only(
                            left: splitViewEnabled
                                ? comment.level * indentPadding
                                : comment.level * indentPadding +
                                      indentLineWidth,
                          ),
                          child: CommentTile(
                            comment: comment,
                            translate: true,
                            commentBackgroundColor: Theme.of(
                              context,
                            ).canvasColor,
                            index: index,
                            level: comment.level,
                            opUsername: state.item.by,
                            fetchMode: state.fetchMode,
                            isResponse: state.isResponse(comment),
                            isCompactCollapsedTileEnabled:
                                preferenceState.isCompactCollapsedTileEnabled,
                            shouldHighlightNewComments:
                                preferenceState.shouldHighlightNewComments,
                            isDev: preferenceState.isDevModeEnabled,
                            isNew: shouldMarkNewComment && !comment.isFromCache,
                            isEyeCandyEnabled:
                                preferenceState.isEyeCandyEnabled,
                            isActionable: !comment.isPending,
                            isCollapsable: !comment.isPending,
                            onLeadingActionTapped: (Comment cmt) =>
                                onSlideActionTapped(
                                  context,
                                  cmt,
                                  context
                                      .read<PreferenceCubit>()
                                      .state
                                      .leadingAction,
                                ),
                            onTrailingActionTapped: (Comment cmt) =>
                                onSlideActionTapped(
                                  context,
                                  cmt,
                                  context
                                      .read<PreferenceCubit>()
                                      .state
                                      .trailingAction,
                                ),
                            onSecondaryActionTapped: (Comment cmt) =>
                                onSlideActionTapped(
                                  context,
                                  cmt,
                                  context
                                      .read<PreferenceCubit>()
                                      .state
                                      .secondaryAction,
                                ),
                            onEditTapped: (Comment cmt) =>
                                onEditTapped(context, cmt),
                            onMoreTapped: onMoreTapped,
                          ),
                        );
                      }
                    }

                    // A row must not scroll the thread to show itself.
                    return _IgnoreShowOnScreen(child: buildRow(index));
                  },
                ),
              );
            },
          ),
        ),
        if (preferenceState.isDevModeEnabled)
          Positioned(
            height: Dimens.pt4,
            bottom: Dimens.zero,
            left: Dimens.zero,
            right: Dimens.zero,
            child: BlocBuilder<CommentsCubit, CommentsState>(
              buildWhen: (CommentsState prev, CommentsState current) =>
                  prev.status != current.status,
              builder: (BuildContext context, CommentsState state) {
                return AnimatedOpacity(
                  opacity: state.status == CommentsStatus.inProgress
                      ? NumSwitch.on
                      : NumSwitch.off,
                  duration: const Duration(
                    milliseconds: _loadingIndicatorOpacityAnimationDuration,
                  ),
                  child: const LinearProgressIndicator(),
                );
              },
            ),
          ),
      ],
    );
    return NotificationListener<ScrollNotification>(
      onNotification: context.read<CommentsCubit>().onThreadScrollNotification,
      child: threadView,
    );
  }

  Future<void> onUpvoteTapped(BuildContext context, Item item) async {
    final AuthBloc authBloc = context.read<AuthBloc>();
    if (authBloc.state.isLoggedIn) {
      final VoteCubit cubit = VoteCubit(
        item: item,
        authBloc: authBloc,
        shouldInitialize: false,
      );
      final bool res = await cubit.upvote();
      if (res && context.mounted) {
        context.showSnackBar(content: SnackBarMessages.voteSubmitted);
      }
    } else {
      HapticFeedbackUtils.error();
      context.showSnackBar(
        content: SnackBarMessages.notLoggedInNoVoting,
        persist: false,
        action: () {
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (BuildContext context) {
              return const LoginDialog();
            },
          );
        },
        label: 'Log in'.i18n,
      );
    }
  }

  Future<void> onDownvoteTapped(BuildContext context, Item item) async {
    final AuthBloc authBloc = context.read<AuthBloc>();
    if (authBloc.state.isLoggedIn) {
      final VoteCubit cubit = VoteCubit(
        item: item,
        authBloc: authBloc,
        shouldInitialize: false,
      );
      await cubit.downvote();
      if (context.mounted) {
        switch (cubit.state.status) {
          case VoteStatus.submitted:
            context.showSnackBar(content: SnackBarMessages.voteSubmitted);
          case VoteStatus.canceled:
            context.showSnackBar(content: SnackBarMessages.voteCanceled);
          case VoteStatus.failureKarmaBelowThreshold:
            context.showSnackBar(content: SnackBarMessages.karmalyBroke);
          case VoteStatus.failureBeHumble:
            context.showSnackBar(
              content: SnackBarMessages.noVotingOnYourOwnComment,
            );
          case VoteStatus.idle:
          case VoteStatus.failure:
          case VoteStatus.failureNotLoggedIn:
            break;
        }
      }
    } else {
      HapticFeedbackUtils.error();
      context.showSnackBar(
        content: SnackBarMessages.notLoggedInNoVoting,
        persist: false,
        action: () {
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (BuildContext context) {
              return const LoginDialog();
            },
          );
        },
        label: 'Log in'.i18n,
      );
    }
  }

  /// Executes whichever [SlideAction] the user has configured for the
  /// leading, secondary, or trailing slidable action on the root item or
  /// on a [CommentTile].
  Future<void> onSlideActionTapped(
    BuildContext context,
    Item item,
    SlideAction action,
  ) async {
    HapticFeedbackUtils.light();

    switch (action) {
      case SlideAction.upvote:
        await onUpvoteTapped(context, item);
      case SlideAction.downvote:
        await onDownvoteTapped(context, item);
      case SlideAction.timeMachine:
        if (item is Comment) {
          DialogProxy.showTimeMachineDialog(
            context,
            commentsCubit: context.read<CommentsCubit>(),
            comment: item,
          );
        }
      case SlideAction.goToParent:
        final CommentsCubit commentsCubit = context.read<CommentsCubit>();
        if (item.id == commentsCubit.state.item.id) {
          if (item is Comment) {
            unawaited(commentsCubit.loadParentThread());
          }
        } else {
          final Comment? parent = commentsCubit.state.comments
              .singleWhereOrNull((Comment c) => c.id == item.parent);
          if (parent != null) {
            unawaited(commentsCubit.scrollToComment(parent));
          }
        }
      case SlideAction.goToRoot:
        if (item is Comment) {
          unawaited(context.read<CommentsCubit>().scrollToRootComment(item));
        }
      case SlideAction.viewProfile:
        _showProfileDialog(context, item.by);
      case SlideAction.searchOnHackerNews:
        DialogProxy.showHackerNewsSearchBottomSheet(context, item.by);
      case SlideAction.searchInThread:
        final CommentsCubit commentsCubit = context.read<CommentsCubit>();
        unawaited(commentsCubit.search(item.by));
        commentsCubit.openInThreadSearch?.call();
      case SlideAction.favorite:
        _onFavoriteTapped(context, item);
      case SlideAction.share:
        await onShareTapped(item, context.rect);
      case SlideAction.viewInBrowser:
        LinkUtils.launch(
          '${Constants.hackerNewsItemLinkPrefix}${item.id}',
          context,
          shouldUseHackiForHnLink: false,
        );
      case SlideAction.reply:
        onReplyTapped(context, item);
      case SlideAction.viewInSeparateThread:
        if (item is Comment) {
          unawaited(
            context.push(
              Paths.item.landing,
              extra: ItemScreenArgs(item: item, shouldUseCommentCache: true),
            ),
          );
        }
    }
  }

  void _onFavoriteTapped(BuildContext context, Item item) {
    final FavCubit favCubit = context.read<FavCubit>();
    final bool isFav = favCubit.state.favIds.contains(item.id);
    if (isFav) {
      favCubit.removeFav(item.id);
      context.showSnackBar(content: 'Removed from favorites.'.i18n);
    } else {
      favCubit.addFav(item.id);
      context.showSnackBar(content: 'Added to favorites.'.i18n);
    }
    HapticFeedbackUtils.success();
  }

  void _showProfileDialog(BuildContext context, String username) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return BlocProvider<UserCubit>(
          create: (_) => UserCubit()..init(userId: username),
          child: BlocBuilder<UserCubit, UserState>(
            builder: (BuildContext context, UserState state) {
              final double fontSize = context
                  .read<PreferenceCubit>()
                  .state
                  .fontSize
                  .fontSize;
              return AlertDialog(
                title: Text(
                  'About {username}'.i18nWith(<String, Object>{
                    'username': username,
                  }),
                ),
                content: state.status == Status.inProgress
                    ? const SizedBox(
                        height: Dimens.pt40,
                        child: Center(child: CustomCircularProgressIndicator()),
                      )
                    : state.user.about.isEmpty
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            'empty'.i18n,
                            style: const TextStyle(color: Palette.grey),
                          ),
                        ],
                      )
                    : SelectableLinkify(
                        text: HtmlUtils.parseHtml(state.user.about),
                        style: TextStyle(fontSize: fontSize),
                        linkStyle: TextStyle(
                          fontSize: fontSize,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        onOpen: (LinkableElement link) =>
                            LinkUtils.launch(link.url, context),
                        semanticsLabel: state.user.about,
                      ),
                actions: <Widget>[
                  TextButton(onPressed: context.pop, child: Text('Okay'.i18n)),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void onReplyTapped(BuildContext context, Item item) {
    HapticFeedbackUtils.light();
    if (item.deleted || item.dead) {
      return;
    }

    if (item.id != context.read<EditCubit>().state.replyingTo?.id) {
      commentEditingController.clear();
    }

    context.read<EditCubit>().onReplyTapped(item);
  }

  void onEditTapped(BuildContext context, Comment cmt) {
    HapticFeedbackUtils.light();
    if (cmt.deleted || cmt.dead) {
      return;
    }
    commentEditingController.clear();
    context.read<EditCubit>().onEditTapped(cmt);
  }
}

class _ParentItemSection extends StatelessWidget {
  const _ParentItemSection({
    required this.state,
    required this.authState,
    required this.preferenceState,
    required this.splitViewEnabled,
    required this.onMoreTapped,
    required this.onSlideActionTapped,
    required this.onStoryUrlTapped,
  });

  final CommentsState state;
  final AuthState authState;
  final PreferenceState preferenceState;
  final bool splitViewEnabled;
  final void Function(Item item, Rect? rect) onMoreTapped;
  final void Function(Item item, SlideAction action) onSlideActionTapped;
  final VoidCallback onStoryUrlTapped;

  @override
  Widget build(BuildContext context) {
    final Item item = state.item;
    return Semantics(
      label: 'Posted by {author} {time}, {title}. {text}'.i18nWith(
        <String, Object>{
          'author': item.by,
          'time': item.timeAgo,
          'title': item.title,
          // ItemText announces the body in the displayed language.
          'text': '',
        },
      ),
      child: Column(
        children: <Widget>[
          if (!splitViewEnabled)
            const Padding(
              padding: EdgeInsets.only(bottom: Dimens.pt6),
              child: OfflineBanner(),
            ),
          DeviceGestureWrapper(
            child: ItemSlidable(
              item: item,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
              unavailableActions: <SlideAction>{
                SlideAction.timeMachine,
                SlideAction.viewInSeparateThread,
                if (item is Story) SlideAction.goToParent,
                if (item is Story) SlideAction.goToRoot,
              },
              onLeadingActionTapped: () => onSlideActionTapped(
                item,
                context.read<PreferenceCubit>().state.leadingAction,
              ),
              onSecondaryActionTapped: () => onSlideActionTapped(
                item,
                context.read<PreferenceCubit>().state.secondaryAction,
              ),
              onTrailingActionTapped: () => onSlideActionTapped(
                item,
                context.read<PreferenceCubit>().state.trailingAction,
              ),
              onMoreTapped: (Rect? rect) => onMoreTapped(item, rect),
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(
                      left: Dimens.pt6,
                      right: Dimens.pt6,
                    ),
                    child: Row(
                      children: <Widget>[
                        Text(
                          item.by,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          textScaler: MediaQuery.of(context).textScaler,
                        ),
                        const Spacer(),
                        Text(
                          preferenceState.displayDateFormat.convertToString(
                            item.time,
                          ),
                          style: TextStyle(
                            color: Theme.of(context).metadataColor,
                          ),
                          textScaler: MediaQuery.of(context).textScaler,
                        ),
                      ],
                    ),
                  ),
                  BlocBuilder<PreferenceCubit, PreferenceState>(
                    buildWhen:
                        (PreferenceState previous, PreferenceState current) =>
                            previous.fontSize != current.fontSize,
                    builder: (BuildContext context, PreferenceState prefState) {
                      final double fontSize = prefState.fontSize.fontSize;
                      return Column(
                        children: <Widget>[
                          if (item is Story)
                            InkWell(
                              enableFeedback: false,
                              onTap: () {
                                if (!state.isOfflineReading &&
                                    prefState.isWebViewBottomSheetEnabled) {
                                  onStoryUrlTapped();
                                } else {
                                  LinkUtils.launch(
                                    item.url,
                                    context,
                                    shouldUseReader: prefState.isReaderEnabled,
                                    isOfflineReading: context
                                        .read<StoriesBloc>()
                                        .state
                                        .isOfflineReading,
                                  );
                                }
                              },
                              onLongPress: () {
                                if (item.url.isNotEmpty) {
                                  Clipboard.setData(
                                    ClipboardData(text: item.url),
                                  ).whenComplete(() {
                                    HapticFeedbackUtils.selection();
                                    if (context.mounted) {
                                      context.showSnackBar(
                                        content: 'Link copied.'.i18n,
                                      );
                                    }
                                  });
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  left: Dimens.pt6,
                                  right: Dimens.pt6,
                                  bottom: Dimens.pt12,
                                  top: Dimens.pt6,
                                ),
                                child: Text.rich(
                                  TextSpan(
                                    children: <TextSpan>[
                                      TextSpan(
                                        semanticsLabel: item.title,
                                        text: item.title,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: fontSize,
                                          color: item.url.isNotEmpty
                                              ? Theme.of(
                                                  context,
                                                ).colorScheme.primary
                                              : null,
                                        ),
                                      ),
                                      if (item.url.isNotEmpty)
                                        TextSpan(
                                          text: ''' (${item.readableUrl})''',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: fontSize - 4,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                        ),
                                    ],
                                  ),
                                  textAlign: TextAlign.center,
                                  textScaler: MediaQuery.of(context).textScaler,
                                ),
                              ),
                            )
                          else
                            const SizedBox(height: Dimens.pt6),
                          if (item.text.isNotEmpty)
                            FadeIn(
                              child: SizedBox(
                                width: double.infinity,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    left: Dimens.pt8,
                                    bottom: Dimens.pt8,
                                  ),
                                  child: ItemText(
                                    item: item,
                                    translate:
                                        item is! Comment || !item.isPending,
                                    textScaler: MediaQuery.of(
                                      context,
                                    ).textScaler,
                                    selectable: true,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  if (item is Story && item.isPoll) ...<Widget>[
                    BlocProvider<PollCubit>(
                      create: (BuildContext context) =>
                          PollCubit(story: item)..init(),
                      child: const PollView(),
                    ),
                    SizedBoxes.pt6,
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: Dimens.zero),
          if (state.onlyShowTargetComment && item is Story) ...<Widget>[
            Center(
              child: TextButton(
                onPressed: () => context.read<CommentsCubit>().loadAll(item),
                child: Text('View all comments'.i18n),
              ),
            ),
            const Divider(height: Dimens.zero),
          ] else ...<Widget>[
            SizedBox(
              height: 48,
              child: Row(
                children: <Widget>[
                  if (item is Story) ...<Widget>[
                    const SizedBox(width: Dimens.pt12),
                    Text(
                      '{score} karma, {count, plural, one{{count} '
                              'comment} other{{count} comments}}'
                          .i18nWith(<String, Object>{
                            'score': item.score,
                            'count': item.descendants,
                          }),
                      style: Theme.of(context).textTheme.labelLarge,
                      textScaler: MediaQuery.of(context).clampedTextScaler,
                    ),
                  ] else ...<Widget>[
                    const SizedBox(width: Dimens.pt4),
                    BlocSelector<CommentsCubit, CommentsState, CommentsStatus>(
                      selector: (CommentsState state) =>
                          state.fetchParentStatus,
                      builder: (BuildContext context, CommentsStatus status) {
                        if (item.parent == -1) return const SizedBox.shrink();
                        return TextButton(
                          onPressed: context
                              .read<CommentsCubit>()
                              .loadParentThread,
                          child: status == CommentsStatus.inProgress
                              ? const SizedBox(
                                  height: Dimens.pt12,
                                  width: Dimens.pt12,
                                  child: CustomCircularProgressIndicator(
                                    strokeWidth: Dimens.pt2,
                                  ),
                                )
                              : Text(
                                  'View Parent'.i18n,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                      ),
                                  textScaler: MediaQuery.of(
                                    context,
                                  ).clampedTextScaler,
                                ),
                        );
                      },
                    ),
                    BlocSelector<CommentsCubit, CommentsState, CommentsStatus>(
                      selector: (CommentsState state) => state.fetchRootStatus,
                      builder: (BuildContext context, CommentsStatus status) {
                        return TextButton(
                          onPressed: context
                              .read<CommentsCubit>()
                              .loadRootThread,
                          child: status == CommentsStatus.inProgress
                              ? const SizedBox(
                                  height: Dimens.pt12,
                                  width: Dimens.pt12,
                                  child: CustomCircularProgressIndicator(
                                    strokeWidth: Dimens.pt2,
                                  ),
                                )
                              : Text(
                                  'View Root'.i18n,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                      ),
                                  textScaler: MediaQuery.of(
                                    context,
                                  ).clampedTextScaler,
                                ),
                        );
                      },
                    ),
                  ],
                  const Spacer(),
                  if (!state.isOfflineReading)
                    CustomDropdownMenu<FetchMode>(
                      menuChildren: FetchMode.values,
                      onSelected: context.read<CommentsCubit>().updateFetchMode,
                      selected: state.fetchMode,
                    ),
                  const SizedBox(width: Dimens.pt6),
                  CustomDropdownMenu<CommentsOrder>(
                    menuChildren: CommentsOrder.values,
                    onSelected: context.read<CommentsCubit>().updateOrder,
                    selected: state.order,
                  ),
                  const SizedBox(width: Dimens.pt4),
                ],
              ),
            ),
            const Divider(height: Dimens.zero),
          ],
          if (state.comments.isEmpty &&
              state.status == CommentsStatus.allLoaded) ...<Widget>[
            const SizedBox(height: 240),
            Center(
              child: Text(
                'Nothing yet'.i18n,
                style: const TextStyle(color: Palette.grey),
              ),
            ),
            SizedBox(height: MediaQuery.of(context).size.height - 240),
          ],
        ],
      ),
    );
  }
}

/// Keeps a row of the thread from scrolling the thread to bring part of
/// itself into view.
///
/// Tapping the text of a comment focuses its [SelectableText], which then
/// asks to have its caret shown on screen. The thread's viewport is centered
/// on whichever row the last jump settled on, and
/// [RenderViewportBase.getOffsetToReveal] does not account for where on
/// screen that center sits. The viewport therefore misjudges the position of
/// the caret by that distance and scrolls to reveal a caret that was already
/// visible, which moved the thread when a comment was tapped to collapse it.
///
/// After a tap the caret is under the finger that placed it, so dropping the
/// request loses nothing there. The cost is that dragging a selection handle
/// to the edge of the screen no longer scrolls the thread.
class _IgnoreShowOnScreen extends SingleChildRenderObjectWidget {
  const _IgnoreShowOnScreen({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderIgnoreShowOnScreen();
}

class _RenderIgnoreShowOnScreen extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {}
}
