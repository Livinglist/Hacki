import 'package:animations/animations.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/blocs/auth/auth_bloc.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/context_extension.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/debouncer.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

class InThreadSearchIconButton extends StatelessWidget {
  const InThreadSearchIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    final TranslationCubit? translationCubit = context
        .read<TranslationCubit?>();
    return OpenContainer(
      closedColor: Palette.transparent,
      openColor: Theme.of(context).canvasColor,
      middleColor: Theme.of(context).canvasColor.withAlpha(120),
      closedShape: const CircleBorder(),
      closedElevation: Dimens.zero,
      openElevation: Dimens.zero,
      transitionType: ContainerTransitionType.fadeThrough,
      closedBuilder: (BuildContext context, void Function() action) {
        context.tryRead<CommentsCubit>()?.openInThreadSearch = action;
        return CustomDescribedFeatureOverlay(
          tapTarget: Icon(
            Icons.search,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
          feature: DiscoverableFeature.searchInThread,
          contentLocation: ContentLocation.below,
          child: IconButton(
            tooltip: 'Search in thread'.i18n,
            icon: Icon(
              Icons.search,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: action,
          ),
        );
      },
      openBuilder: (_, void Function({Object? returnValue}) action) {
        final Widget view = _InThreadSearchView(
          commentsCubit: context.read<CommentsCubit>(),
          action: action,
        );
        return translationCubit == null
            ? view
            : BlocProvider<TranslationCubit>.value(
                value: translationCubit,
                child: view,
              );
      },
    );
  }
}

class _InThreadSearchView extends StatefulWidget {
  const _InThreadSearchView({
    required this.commentsCubit,
    required this.action,
  });

  final CommentsCubit commentsCubit;
  final void Function({Object? returnValue}) action;

  @override
  State<_InThreadSearchView> createState() => _InThreadSearchViewState();
}

class _InThreadSearchViewState extends State<_InThreadSearchView> {
  final ScrollController scrollController = ScrollController();
  final FocusNode focusNode = FocusNode();
  final TextEditingController textEditingController = TextEditingController();
  final Debouncer debouncer = Debouncer(delay: AppDurations.oneSecond);

  @override
  void initState() {
    super.initState();
    widget.commentsCubit.setInThreadSearchActive(true);
    scrollController.addListener(onScroll);
    textEditingController.text = widget.commentsCubit.state.inThreadSearchQuery;
    Future<void>.delayed(AppDurations.ms300, () {
      if (!mounted) return;
      if (textEditingController.text.isEmpty &&
          !widget.commentsCubit.state.isNewInSearchSelected &&
          !widget.commentsCubit.state.isDeadInSearchSelected) {
        focusNode.requestFocus();
      }

      if (widget.commentsCubit.state.matchedComments.isNotEmpty) {
        scrollController.animateTo(
          widget.commentsCubit.inThreadSearchOffset,
          duration: AppDurations.ms300,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    debouncer.dispose();
    widget.commentsCubit.setInThreadSearchActive(false);
    scrollController
      ..removeListener(onScroll)
      ..dispose();
    focusNode.dispose();
    textEditingController.dispose();
    super.dispose();
  }

  void onScroll() {
    focusNode.unfocus();
    widget.commentsCubit.inThreadSearchOffset = scrollController.offset;
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<CommentsCubit>.value(
      value: widget.commentsCubit,
      child: BlocBuilder<CommentsCubit, CommentsState>(
        buildWhen: (CommentsState previous, CommentsState current) =>
            previous.matchedComments != current.matchedComments ||
            previous.inThreadSearchQuery != current.inThreadSearchQuery ||
            previous.inThreadSearchAuthor != current.inThreadSearchAuthor ||
            previous.inThreadSearchStatus != current.inThreadSearchStatus ||
            previous.isNewInSearchSelected != current.isNewInSearchSelected ||
            previous.isDeadInSearchSelected != current.isDeadInSearchSelected,
        builder: (BuildContext context, CommentsState state) {
          final AuthState authState = context.read<AuthBloc>().state;
          final bool isShowDeadEnabled = context
              .read<PreferenceCubit>()
              .state
              .isShowDeadEnabled;
          return Scaffold(
            resizeToAvoidBottomInset: true,
            appBar: AppBar(
              backgroundColor: Theme.of(context).canvasColor,
              elevation: Dimens.zero,
              leadingWidth: Dimens.zero,
              leading: const SizedBox.shrink(),
              title: Padding(
                padding: const EdgeInsets.only(bottom: Dimens.pt8),
                child: Flex(
                  direction: Axis.horizontal,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: textEditingController,
                        focusNode: focusNode,
                        cursorColor: Theme.of(context).colorScheme.primary,
                        autocorrect: false,
                        decoration: InputDecoration(
                          hintText: 'Search in this thread'.i18n,
                          suffixText:
                              '{count, plural, one{{count} result} '
                                      'other{{count} results}}'
                                  .i18nWith(<String, Object>{
                                    'count': state.matchedComments.length,
                                  }),
                        ),
                        onChanged: (String text) => debouncer.run(
                          () => widget.commentsCubit.search(
                            text,
                            author: state.inThreadSearchAuthor,
                            isNewSelected: state.isNewInSearchSelected,
                            isDeadSelected: state.isDeadInSearchSelected,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      onPressed: widget.action,
                    ),
                  ],
                ),
              ),
            ),
            body: ListView(
              controller: scrollController,
              shrinkWrap: true,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const SizedBox(width: Dimens.pt12),
                    CustomChip(
                      selected: state.inThreadSearchAuthor == state.item.by,
                      label: 'by OP'.i18n,
                      onSelected: (bool value) {
                        if (value) {
                          widget.commentsCubit.search(
                            state.inThreadSearchQuery,
                            author: state.item.by,
                            isNewSelected: state.isNewInSearchSelected,
                            isDeadSelected: state.isDeadInSearchSelected,
                          );
                        } else {
                          widget.commentsCubit.search(
                            state.inThreadSearchQuery,
                            isNewSelected: state.isNewInSearchSelected,
                            isDeadSelected: state.isDeadInSearchSelected,
                          );
                        }
                      },
                    ),
                    if (authState.isLoggedIn) ...<Widget>[
                      const SizedBox(width: Dimens.pt12),
                      CustomChip(
                        selected:
                            state.inThreadSearchAuthor == authState.username,
                        label: 'by me'.i18n,
                        onSelected: (bool value) {
                          if (value) {
                            widget.commentsCubit.search(
                              state.inThreadSearchQuery,
                              author: authState.username,
                              isNewSelected: state.isNewInSearchSelected,
                              isDeadSelected: state.isDeadInSearchSelected,
                            );
                          } else {
                            widget.commentsCubit.search(
                              state.inThreadSearchQuery,
                              isNewSelected: state.isNewInSearchSelected,
                              isDeadSelected: state.isDeadInSearchSelected,
                            );
                          }
                        },
                      ),
                    ],
                    if (widget.commentsCubit.hasNewComment) ...<Widget>[
                      const SizedBox(width: Dimens.pt12),
                      CustomChip(
                        selected: state.isNewInSearchSelected,
                        label: 'new'.i18n,
                        onSelected: (bool value) {
                          if (value) {
                            widget.commentsCubit.search(
                              state.inThreadSearchQuery,
                              author: state.inThreadSearchAuthor,
                              isNewSelected: value,
                              isDeadSelected: state.isDeadInSearchSelected,
                            );
                          } else {
                            widget.commentsCubit.search(
                              state.inThreadSearchQuery,
                              author: state.inThreadSearchAuthor,
                              isNewSelected: value,
                              isDeadSelected: state.isDeadInSearchSelected,
                            );
                          }
                        },
                      ),
                    ],
                    if (isShowDeadEnabled) ...<Widget>[
                      const SizedBox(width: Dimens.pt12),
                      CustomChip(
                        selected: state.isDeadInSearchSelected,
                        label: 'dead'.i18n,
                        onSelected: (bool value) {
                          widget.commentsCubit.search(
                            state.inThreadSearchQuery,
                            author: state.inThreadSearchAuthor,
                            isNewSelected: state.isNewInSearchSelected,
                            isDeadSelected: value,
                          );
                        },
                      ),
                    ],
                    const SizedBox(width: Dimens.pt12),
                    CustomChip(
                      selected: false,
                      label: 'clear'.i18n,
                      onSelected: (_) {
                        HapticFeedbackUtils.selection();
                        if (textEditingController.text.isNotEmpty) {
                          textEditingController.clear();
                          widget.commentsCubit.search(
                            '',
                            author: state.inThreadSearchAuthor,
                            isNewSelected: state.isNewInSearchSelected,
                            isDeadSelected: state.isDeadInSearchSelected,
                          );
                        }
                        focusNode.requestFocus();
                      },
                    ),
                  ],
                ),
                if (state.matchedComments.isEmpty &&
                    state.inThreadSearchStatus.isSuccessful)
                  FadeIn(
                    child: Center(
                      child: SizedBox(
                        height: Dimens.pt200,
                        child: Center(
                          child: Text(
                            'Nothing found...'.i18n,
                            style: TextStyle(
                              color: Theme.of(context).disabledColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  for (final Comment comment in state.matchedComments)
                    CommentTile(
                      key: ValueKey<int>(comment.id),
                      comment: comment,
                      translate: true,
                      searchQuery: state.inThreadSearchQuery,
                      fetchMode: FetchMode.lazy,
                      isActionable: false,
                      isCollapsable: false,
                      isSelectable: false,
                      shouldHighlightNewComments: context
                          .read<PreferenceCubit>()
                          .state
                          .shouldHighlightNewComments,
                      onTap: () {
                        widget.action();

                        widget.commentsCubit.scrollToComment(comment);
                      },
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}
