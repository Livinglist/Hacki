import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/lazy_fetch_load_button.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class CommentTile extends StatelessWidget {
  const CommentTile({
    required this.comment,
    required this.fetchMode,
    super.key,
    this.onMoreTapped,
    this.translate = false,
    this.searchQuery = '',
    this.onEditTapped,
    this.onTrailingActionTapped,
    this.onLeadingActionTapped,
    this.onSecondaryActionTapped,
    this.opUsername,
    this.isDev = false,
    this.isActionable = true,
    this.isCollapsable = true,
    this.isSelectable = true,
    this.isResponse = false,
    this.isNew = false,
    this.isEyeCandyEnabled = false,
    this.isCompactCollapsedTileEnabled = false,
    this.shouldHighlightNewComments = false,
    this.shouldShowDivider = true,
    this.level = 0,
    this.index,
    this.onTap,
    this.commentBackgroundColor = Colors.transparent,
  });

  final bool translate;
  final String searchQuery;
  final String? opUsername;
  final Comment comment;
  final int level;
  final int? index;
  final bool isDev;
  final bool isActionable;
  final bool isCollapsable;
  final bool isSelectable;
  final bool isResponse;
  final bool isNew;
  final bool isEyeCandyEnabled;
  final bool isCompactCollapsedTileEnabled;
  final bool shouldHighlightNewComments;
  final bool shouldShowDivider;
  final FetchMode fetchMode;
  final Color commentBackgroundColor;

  final void Function(Comment, Rect?)? onMoreTapped;
  final void Function(Comment)? onEditTapped;

  /// Triggered by the single action on the trailing pane, whichever
  /// [SlideAction] the user has configured as the trailing action. This
  /// pane renders on the right by default, or on the left when the user
  /// has swapped the slidable panes in settings.
  final void Function(Comment)? onTrailingActionTapped;

  /// Triggered by the first action on the leading pane, whichever
  /// [SlideAction] the user has configured as the leading action. This
  /// pane renders on the left by default, or on the right when the user
  /// has swapped the slidable panes in settings.
  final void Function(Comment)? onLeadingActionTapped;

  /// Triggered by the second action on the leading pane, whichever
  /// [SlideAction] the user has configured as the secondary action.
  final void Function(Comment)? onSecondaryActionTapped;

  /// Override for search screen.
  final VoidCallback? onTap;

  /// Hacker News renders dead comments in a faded color as well.
  static const double _deadTextOpacity = 0.6;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder2<
      PreferenceCubit,
      PreferenceState,
      BlocklistCubit,
      BlocklistState
    >(
      builder:
          (
            BuildContext context,
            PreferenceState prefState,
            BlocklistState blocklistState,
          ) {
            final bool isDarkModeEnabled =
                Theme.of(context).brightness == Brightness.dark;
            final (Color, Color) slidableColors = level > 0
                ? ColorUtils.getRainbowColor(
                    level,
                    Theme.of(context).canvasColor,
                    isDarkModeEnabled: isDarkModeEnabled,
                  )
                : (
                    Theme.of(context).colorScheme.primaryContainer,
                    Theme.of(context).colorScheme.onPrimaryContainer,
                  );
            final Color backgroundColor = slidableColors.$1;
            final Color foregroundColor = slidableColors.$2;

            /// A dead comment read with showdead is displayed like any other
            /// comment, dimmed and marked as dead.
            final bool isDeadShown =
                comment.isDeadWithText && prefState.isShowDeadEnabled;
            final bool isDeadConcealed = comment.dead && !isDeadShown;

            int newCommentsCount = 0;
            int hiddenCommentsCount = 0;
            bool hasNewReplies = false;

            if (isActionable) {
              final (int, int)? hiddenAndNewCommentsCount = context
                  .tryRead<CommentsCubit>()
                  ?.collapsedCount(
                    comment,
                    countNewComments: shouldHighlightNewComments,
                  );
              newCommentsCount = hiddenAndNewCommentsCount?.$2 ?? 0;
              hiddenCommentsCount =
                  (hiddenAndNewCommentsCount?.$1 ?? 0) - newCommentsCount;
              hasNewReplies = newCommentsCount > 0;
            }

            final Widget child = DeviceGestureWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ItemSlidable(
                    item: comment,
                    enabled: isActionable,
                    backgroundColor: backgroundColor,
                    foregroundColor: foregroundColor,
                    onLeadingActionTapped: onLeadingActionTapped == null
                        ? null
                        : () => onLeadingActionTapped?.call(comment),
                    onSecondaryActionTapped: onSecondaryActionTapped == null
                        ? null
                        : () => onSecondaryActionTapped?.call(comment),
                    onTrailingActionTapped: onTrailingActionTapped == null
                        ? null
                        : () => onTrailingActionTapped?.call(comment),
                    onEditTapped: onEditTapped == null
                        ? null
                        : () => onEditTapped?.call(comment),
                    onMoreTapped: (Rect? rect) =>
                        onMoreTapped?.call(comment, rect),
                    child: InkWell(
                      splashFactory: NoSplash.splashFactory,
                      onTap: () {
                        if (isCollapsable) {
                          HapticFeedbackUtils.selection();
                          _collapse(context);
                        } else {
                          onTap?.call();
                        }
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(
                              left: Dimens.pt6,
                              right: Dimens.pt6,
                              top: Dimens.pt6,
                            ),
                            child: Row(
                              children: <Widget>[
                                Text(
                                  comment.by,
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  textScaler: MediaQuery.of(context).textScaler,
                                ),
                                if (isDeadShown)
                                  Text(
                                    ' [${'dead'.i18n}]',
                                    style: const TextStyle(color: Palette.grey),
                                    textScaler: MediaQuery.of(
                                      context,
                                    ).textScaler,
                                  ),
                                if (comment.by == opUsername) ...<Widget>[
                                  SizedBoxes.pt6,
                                  const Icon(
                                    Icons.arrow_back_sharp,
                                    size: TextDimens.pt12,
                                  ),
                                  SizedBoxes.pt6,
                                  Text(
                                    'OP'.i18n,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                                if (index != null)
                                  Text(
                                    ' #${index! + 1}',
                                    style: const TextStyle(color: Palette.grey),
                                    textScaler: MediaQuery.of(
                                      context,
                                    ).textScaler,
                                  ),
                                if (kDebugMode || isDev)
                                  Text(
                                    ' ${comment.id}',
                                    style: const TextStyle(color: Palette.grey),
                                    textScaler: MediaQuery.of(
                                      context,
                                    ).textScaler,
                                  ),
                                if (isResponse)
                                  const Padding(
                                    padding: EdgeInsets.only(left: Dimens.pt4),
                                    child: Icon(
                                      Icons.reply,
                                      size: Dimens.pt16,
                                      color: Palette.grey,
                                    ),
                                  ),
                                if (comment.isPending)
                                  const Padding(
                                    padding: EdgeInsets.only(left: Dimens.pt4),
                                    child: Icon(
                                      Icons.schedule,
                                      size: Dimens.pt16,
                                      color: Palette.grey,
                                    ),
                                  ),
                                if (shouldHighlightNewComments && comment.isNew)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: Dimens.pt4,
                                    ),
                                    child: Icon(
                                      Icons.fiber_new,
                                      size: Dimens.pt16,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primaryContainer,
                                    ),
                                  )
                                else if (shouldHighlightNewComments &&
                                    hasNewReplies)
                                  const Padding(
                                    padding: EdgeInsets.only(left: Dimens.pt4),
                                    child: Icon(
                                      Icons.mark_unread_chat_alt,
                                      size: Dimens.pt16,
                                      color: Palette.grey,
                                    ),
                                  ),
                                const Spacer(),
                                Text(
                                  prefState.displayDateFormat.convertToString(
                                    comment.time,
                                  ),
                                  style: TextStyle(
                                    color: Theme.of(context).metadataColor,
                                  ),
                                  textScaler: MediaQuery.of(context).textScaler,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              // Keep both text views translated while one
                              // fades out during the collapse animation.
                              AnimatedCrossFade(
                                duration: AppDurations.commentExpansion,
                                crossFadeState:
                                    isActionable && comment.isCollapsedByUser
                                    ? CrossFadeState.showFirst
                                    : CrossFadeState.showSecond,
                                firstChild: Padding(
                                  padding: EdgeInsets.only(
                                    left: Dimens.pt8,
                                    right: Dimens.pt2,

                                    /// No need for extra top padding if
                                    /// compact collapsed tile is enabled.
                                    top: isCompactCollapsedTileEnabled
                                        ? Dimens.zero
                                        : Dimens.pt6,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          if (isCompactCollapsedTileEnabled)
                                            const SizedBox.shrink()
                                          else if (comment.hidden)
                                            const CenteredText.hidden()
                                          else if (comment.deleted)
                                            const CenteredText.deleted()
                                          else if (isDeadConcealed)
                                            const CenteredText.dead()
                                          else if (blocklistState.blocklist
                                              .contains(comment.by))
                                            const CenteredText.blocked()
                                          else
                                            Expanded(
                                              child: _collapsedPreview(
                                                context,
                                                prefState,
                                              ),
                                            ),
                                        ],
                                      ),
                                      SizedBoxes.pt6,
                                      CenteredText(
                                        text:
                                            '{newCount, plural, =0 '
                                                    '{collapsed '
                                                    '({hiddenCount})} other '
                                                    '{collapsed ({hiddenCount} '
                                                    '+ {newCount} new)}}'
                                                .i18nWith(<String, Object>{
                                                  'hiddenCount':
                                                      hiddenCommentsCount,
                                                  'newCount': newCommentsCount,
                                                }),
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.8),
                                      ),
                                    ],
                                  ),
                                ),
                                secondChild: Padding(
                                  padding: const EdgeInsets.only(
                                    left: Dimens.pt8,
                                    right: Dimens.pt2,
                                    top: Dimens.pt6,
                                    bottom: Dimens.pt12,
                                  ),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: Semantics(
                                      label: 'At level {level}.'.i18nWith(
                                        <String, Object>{
                                          'level': comment.level,
                                        },
                                      ),
                                      child: () {
                                        if (comment.hidden) {
                                          return const CenteredText.hidden();
                                        } else if (comment.deleted) {
                                          return const CenteredText.deleted();
                                        } else if (isDeadConcealed) {
                                          return const CenteredText.dead();
                                        } else if (blocklistState.blocklist
                                            .contains(comment.by)) {
                                          return const CenteredText.blocked();
                                        } else {
                                          final Widget text = ItemText(
                                            key: ValueKey<int>(comment.id),
                                            item: comment,
                                            translate:
                                                translate && !comment.isPending,
                                            searchQuery: searchQuery,
                                            selectable: isSelectable,
                                            textScaler: MediaQuery.of(
                                              context,
                                            ).textScaler,
                                            onTap: () {
                                              if (isCollapsable) {
                                                HapticFeedbackUtils.selection();
                                                _onTextTapped(context);
                                              } else {
                                                onTap?.call();
                                              }
                                            },
                                          );
                                          return isDeadShown
                                              ? Opacity(
                                                  opacity: _deadTextOpacity,
                                                  child: text,
                                                )
                                              : text;
                                        }
                                      }(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          AnimatedCrossFade(
                            firstChild: LazyFetchLoadButton(comment: comment),
                            secondChild: const SizedBox(
                              height: 0,
                              width: double.infinity,
                            ),
                            crossFadeState: _shouldShowLoadButton(context)
                                ? CrossFadeState.showFirst
                                : CrossFadeState.showSecond,
                            duration: AppDurations.commentExpansion,
                          ),
                          if (shouldShowDivider)
                            const Divider(height: Dimens.zero),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );

            final AuthState authState = context.read<AuthBloc>().state;
            final bool isMyComment =
                authState.isLoggedIn &&
                comment.deleted == false &&
                authState.username == comment.by;

            Widget wrapper = Material(
              clipBehavior: Clip.hardEdge,
              color: () {
                if (isMyComment) {
                  return Theme.of(context).colorScheme.surfaceContainerHigh;
                } else if (shouldHighlightNewComments && comment.isNew) {
                  return Theme.of(context).colorScheme.surfaceContainerLow;
                }
                return commentBackgroundColor;
              }(),
              child: FadeIn(child: child),
            );

            /// This makes the left part of the thread that doesn't contain
            /// any text able to recognize for back gesture.
            if (<int>[0, 1, 2, 3].contains(level)) {
              wrapper = Stack(
                children: <Widget>[
                  wrapper,
                  Positioned(
                    left: Dimens.zero,
                    top: Dimens.zero,
                    bottom: Dimens.zero,
                    width: Dimens.pt24,
                    child: Container(color: Palette.transparent),
                  ),
                ],
              );
            }

            return wrapper;
          },
    );
  }

  Widget _collapsedPreview(BuildContext context, PreferenceState preference) {
    Widget preview(String text) => Text(
      text,
      style: TextStyle(
        color: Theme.of(context).disabledColor,
        fontSize: preference.fontSize.fontSize,
        overflow: TextOverflow.ellipsis,
      ),
      maxLines: 1,
    );

    final Widget original = preview(comment.text);
    if (!translate || !isActionable || comment.isPending) {
      return original;
    }
    return TranslatedText(
      commentId: comment.id,
      source: comment.text,
      builder: (_, String text) => preview(text),
      child: original,
    );
  }

  void _onTextTapped(BuildContext context) {
    if (context.read<PreferenceCubit>().state.isTapAnywhereToCollapseEnabled) {
      _collapse(context);
    }
  }

  void _collapse(BuildContext context) {
    final CommentsCubit commentsCubit = context.read<CommentsCubit>();

    /// When text selection context menu is being displayed,
    /// ignore the collapse request.
    if (commentsCubit.isCommentLocked(comment)) {
      commentsCubit.unlock();
      return;
    }

    // Tapping the text focuses its SelectableText, which then asks to have
    // its caret shown on screen.
    final FocusNode? focus = FocusManager.instance.primaryFocus;
    commentsCubit.logCollapseTap(
      'tile tap id=${comment.id} '
      'wasCollapsed=${comment.isCollapsedByUser} '
      'focus=${focus?.context?.widget.runtimeType}'
      '(${focus?.debugLabel})',
    );

    if (comment.isCollapsedByUser) {
      commentsCubit.uncollapse(comment);
    } else {
      commentsCubit.collapse(comment);
    }

    final List<Comment> comments = commentsCubit.state.comments;
    final int indexOfComment = comments.indexWhere(
      (Comment c) => c.id == comment.id,
    );
    if (indexOfComment < comments.length) {
      final double? leadingEdge = commentsCubit
          .itemPositionsListener
          .itemPositions
          .value
          .singleWhereOrNull((ItemPosition e) => e.index - 1 == indexOfComment)
          ?.itemLeadingEdge;
      final bool willBeOutsideOfScreen =
          leadingEdge != null && leadingEdge < 0.1;
      commentsCubit.logCollapseTap(
        'tile tap id=${comment.id} listIndex=${indexOfComment + 1} '
        'leadingEdge=$leadingEdge '
        'followUpScroll=$willBeOutsideOfScreen',
      );

      if (willBeOutsideOfScreen) {
        Future<void>.delayed(AppDurations.ms200, () {
          unawaited(
            commentsCubit.scrollTo(
              index: indexOfComment + 1,
              alignment: 0.15,
              duration: AppDurations.ms300,
            ),
          );
        });
      }
    }
  }

  bool _shouldShowLoadButton(BuildContext context) {
    final CommentsState? commentsState = context
        .tryRead<CommentsCubit>()
        ?.state;
    return isActionable &&
        fetchMode == FetchMode.lazy &&
        comment.kids.isNotEmpty &&
        comment.isCollapsedByUser == false &&
        commentsState?.commentIds.contains(comment.kids.first) == false &&
        commentsState?.onlyShowTargetComment == false;
  }
}
