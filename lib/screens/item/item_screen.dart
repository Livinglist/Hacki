import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/cubits/translation/translation_cubit.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:scrolls_to_top/scrolls_to_top.dart';

class ItemScreenArgs extends Equatable {
  const ItemScreenArgs({
    required this.item,
    this.shouldOnlyShowTargetComment = false,
    this.shouldMarkNewComment = false,
    this.shouldUseCommentCache = false,
    this.targetComments,
  });

  final Item item;
  final bool shouldOnlyShowTargetComment;
  final bool shouldMarkNewComment;
  final List<Comment>? targetComments;

  /// when the user is trying to view a sub-thread from a main thread, we don't
  /// need to fetch comments from [HackerNewsRepository] since we have some,
  /// if not all, comments cached in [CommentCache].
  final bool shouldUseCommentCache;

  @override
  List<Object?> get props => <Object?>[
    item,
    shouldOnlyShowTargetComment,
    shouldMarkNewComment,
    targetComments,
    shouldUseCommentCache,
  ];
}

class ItemScreen extends StatefulWidget {
  const ItemScreen({
    required this.item,
    required this.parentComments,
    super.key,
    this.splitViewEnabled = false,
    this.shouldMarkNewComment = false,
    this.showBackButton = false,
  });

  static const String routeName = 'item';

  static Widget phone(ItemScreenArgs args, {bool showBackButton = false}) {
    return MultiBlocProvider(
      providers: <BlocProvider<dynamic>>[
        BlocProvider<TranslationCubit>(
          create: (BuildContext context) => TranslationCubit()
            ..initialize(
              targetLanguage: context
                  .read<PreferenceCubit>()
                  .state
                  .translationLanguageCode,
            ),
        ),
        BlocProvider<CommentsCubit>(
          create: (BuildContext context) =>
              CommentsCubit(
                filterCubit: context.read<FilterCubit>(),
                preferenceCubit: context.read<PreferenceCubit>(),
                isOfflineReading: context
                    .read<StoriesBloc>()
                    .state
                    .isOfflineReading,
                item: args.item,
                defaultFetchMode: context
                    .read<PreferenceCubit>()
                    .state
                    .fetchMode,
                defaultCommentsOrder: context
                    .read<PreferenceCubit>()
                    .state
                    .order,
              )..init(
                shouldOnlyShowTargetComment: args.shouldOnlyShowTargetComment,
                targetAncestors: args.targetComments,
                shouldUseCommentCacheInMemory: args.shouldUseCommentCache,
                onError: (AppException e) =>
                    context.showErrorSnackBar(e.message, e.error),
              ),
        ),
      ],
      child: ItemScreen(
        item: args.item,
        parentComments: args.targetComments ?? <Comment>[],
        shouldMarkNewComment: args.shouldMarkNewComment,
        showBackButton: showBackButton,
      ),
    );
  }

  static Widget tablet(BuildContext context, ItemScreenArgs args) {
    return PopScope(
      canPop: () {
        if (context.read<SplitViewCubit>().state.expanded) {
          context.read<SplitViewCubit>().zoom();
          return false;
        } else {
          return true;
        }
      }(),
      child: MultiBlocProvider(
        key: ValueKey<ItemScreenArgs>(args),
        providers: <BlocProvider<dynamic>>[
          BlocProvider<TranslationCubit>(
            create: (BuildContext context) => TranslationCubit()
              ..initialize(
                targetLanguage: context
                    .read<PreferenceCubit>()
                    .state
                    .translationLanguageCode,
              ),
          ),
          BlocProvider<CommentsCubit>(
            create: (BuildContext context) =>
                CommentsCubit(
                  filterCubit: context.read<FilterCubit>(),
                  preferenceCubit: context.read<PreferenceCubit>(),
                  isOfflineReading: context
                      .read<StoriesBloc>()
                      .state
                      .isOfflineReading,
                  item: args.item,
                  defaultFetchMode: context
                      .read<PreferenceCubit>()
                      .state
                      .fetchMode,
                  defaultCommentsOrder: context
                      .read<PreferenceCubit>()
                      .state
                      .order,
                )..init(
                  shouldOnlyShowTargetComment: args.shouldOnlyShowTargetComment,
                  targetAncestors: args.targetComments,
                  onError: (AppException e) =>
                      context.showErrorSnackBar(e.message, e.error),
                ),
          ),
        ],
        child: ItemScreen(
          item: args.item,
          parentComments: args.targetComments ?? <Comment>[],
          splitViewEnabled: true,
          shouldMarkNewComment: args.shouldMarkNewComment,
        ),
      ),
    );
  }

  final bool splitViewEnabled;
  final bool shouldMarkNewComment;
  final bool showBackButton;
  final Item item;
  final List<Comment> parentComments;

  @override
  _ItemScreenState createState() => _ItemScreenState();
}

class _ItemScreenState extends State<ItemScreen>
    with RouteAware, ItemActionMixin {
  final TextEditingController commentEditingController =
      TextEditingController();
  final FocusNode focusNode = FocusNode();
  final ScrollOffsetListener scrollOffsetListener =
      ScrollOffsetListener.create();
  final Throttle storyLinkTapThrottle = Throttle(
    delay: _storyLinkTapThrottleDelay,
  );
  final Throttle featureDiscoveryDismissThrottle = Throttle(
    delay: _featureDiscoveryDismissThrottleDelay,
  );
  final GlobalKey fontSizeIconButtonKey = GlobalKey();
  StreamSubscription<double>? scrollOffsetSubscription;

  static const Duration _storyLinkTapThrottleDelay = AppDurations.twoSeconds;
  static const Duration _featureDiscoveryDismissThrottleDelay =
      AppDurations.oneSecond;
  static const double _indentPadding = 8;
  static const double _indentLineWidth = 2;
  final ItemScreenWebViewController _webViewController =
      ItemScreenWebViewController();

  @override
  void didPop() {
    super.didPop();
    if (context.read<EditCubit>().state.text.isNullOrEmpty) {
      context.read<EditCubit>().reset();
    }
  }

  @override
  void didPushNext() {
    super.didPushNext();
    focusNode.unfocus();
  }

  void onBackTapped() {
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      unawaited(SystemNavigator.pop());
    }
  }

  @override
  void initState() {
    super.initState();

    final Item item = widget.item;
    if (item is Story) {
      unawaited(context.read<HistoryCubit>().recordStory(item));
    }

    SchedulerBinding.instance.addPostFrameCallback((_) {
      final ModalRoute<dynamic>? route = ModalRoute.of(context);

      if (route == null) return;

      locator.get<RouteObserver<ModalRoute<dynamic>>>().subscribe(this, route);
    });

    scrollOffsetSubscription = scrollOffsetListener.changes.listen(
      removeReplyBoxFocusOnScroll,
    );

    commentEditingController.text = context.read<EditCubit>().state.text ?? '';
  }

  @override
  void dispose() {
    commentEditingController.dispose();
    storyLinkTapThrottle.dispose();
    featureDiscoveryDismissThrottle.dispose();
    focusNode.dispose();
    scrollOffsetSubscription?.cancel();
    _webViewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isOfflineReading = context
        .read<CommentsCubit>()
        .state
        .isOfflineReading;
    final bool isWebViewBottomSheetEnabled = context
        .select<PreferenceCubit, bool>(
          (PreferenceCubit cubit) => cubit.state.isWebViewBottomSheetEnabled,
        );
    final bool shouldShowWebViewBottomSheet =
        !isOfflineReading &&
        isWebViewBottomSheetEnabled &&
        widget.item is Story &&
        widget.item.url.isNotEmpty;

    /// Read here instead of inside [FloatingSkipButtons] since [Scaffold]
    /// strips the bottom view inset from the [MediaQuery] of its body.
    return MultiBlocListener(
      listeners: <BlocListener<dynamic, dynamic>>[
        BlocListener<TranslationCubit, TranslationState>(
          listenWhen: (TranslationState previous, TranslationState current) =>
              previous.error == null && current.error != null,
          listener: (BuildContext context, TranslationState state) =>
              context.showSnackBar(
                content: 'Translation unavailable. Showing original text.'.i18n,
                label: 'Retry'.i18n,
                action: context.read<TranslationCubit>().retry,
              ),
        ),
        BlocListener<PreferenceCubit, PreferenceState>(
          listenWhen: (PreferenceState previous, PreferenceState current) =>
              previous.translationLanguageCode !=
              current.translationLanguageCode,
          listener: (BuildContext context, PreferenceState state) => context
              .read<TranslationCubit>()
              .setTargetLanguage(state.translationLanguageCode),
        ),
        BlocListener<PostCubit, PostState>(
          listener: (BuildContext context, PostState postState) {
            if (postState.status == Status.success) {
              final String msg =
                  context.read<EditCubit>().state.replyingTo == null
                  ? 'Comment updated! {face}'.i18nWith(<String, Object>{
                      'face': Constants.happyFace,
                    })
                  : 'Comment submitted! {face}'.i18nWith(<String, Object>{
                      'face': Constants.happyFace,
                    });
              HapticFeedbackUtils.success();
              showSnackBar(content: msg);

              final String? text = postState.text;
              final int? parentId = postState.parentId;
              final int? editedId = postState.editedId;
              if (text != null && parentId != null) {
                unawaited(
                  context.read<CommentsCubit>().addPendingReply(
                    parentId: parentId,
                    text: text,
                    author: context.read<AuthBloc>().state.username,
                  ),
                );
              } else if (text != null && editedId != null) {
                unawaited(
                  context.read<CommentsCubit>().updateCommentText(
                    id: editedId,
                    text: text,
                  ),
                );
              }

              context.read<EditCubit>().onReplySubmittedSuccessfully();
              context.read<PostCubit>().reset();
            } else if (postState.status == Status.failure) {
              showErrorSnackBar();
              HapticFeedbackUtils.error();
              context.read<PostCubit>().reset();
            }
          },
        ),
        BlocListener<EditCubit, EditState>(
          listenWhen: (EditState previous, EditState current) {
            return previous.replyingTo != current.replyingTo ||
                previous.itemBeingEdited != current.itemBeingEdited ||
                commentEditingController.text != current.text;
          },
          listener: (BuildContext context, EditState editState) {
            if (editState.replyingTo != null ||
                editState.itemBeingEdited != null) {
              if (editState.text == null) {
                commentEditingController.clear();
              } else {
                final String text = editState.text!;
                commentEditingController
                  ..text = text
                  ..selection = TextSelection.fromPosition(
                    TextPosition(offset: text.length),
                  );
              }
            } else {
              commentEditingController.clear();
            }
          },
        ),
      ],
      child: widget.splitViewEnabled
          ? Material(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  const Positioned.fill(
                    child: ItemScreenBackground(
                      indentPadding: _indentPadding,
                      indentLineWidth: _indentLineWidth,
                      shouldShowRootLevelLine: false,
                    ),
                  ),
                  Positioned.fill(
                    child: MainView(
                      topPadding: context.topPadding,
                      indentPadding: _indentPadding,
                      scrollOffsetListener: scrollOffsetListener,
                      commentEditingController: commentEditingController,
                      preferenceState: context.read<PreferenceCubit>().state,
                      splitViewEnabled: widget.splitViewEnabled,
                      indentLineWidth: _indentLineWidth,
                      onMoreTapped: (Item item, Rect? rect) => onMoreTapped(
                        item,
                        rect,
                        parent: item,
                        onSearchInThreadTapped: () {
                          context.pop();
                          context.read<CommentsCubit>()
                            ..search(item.by)
                            ..openInThreadSearch?.call();
                        },
                        onReplyTapped: () => onReplyTapped(item),
                      ),
                      onShareTapped: (Item item, Rect? rect) =>
                          onShareTapped(item, rect, parent: item),
                      onStoryUrlTapped: _webViewController.show,
                      shouldMarkNewComment: widget.shouldMarkNewComment,
                    ),
                  ),
                  BlocBuilder<SplitViewCubit, SplitViewState>(
                    buildWhen:
                        (SplitViewState previous, SplitViewState current) =>
                            previous.expanded != current.expanded,
                    builder: (BuildContext context, SplitViewState state) {
                      return Positioned(
                        top: Dimens.zero,
                        left: Dimens.zero,
                        right: Dimens.zero,
                        child: CustomAppBar(
                          context: context,
                          backgroundColor: Theme.of(
                            context,
                          ).canvasColor.withValues(alpha: 0.6),
                          foregroundColor: Theme.of(context).iconTheme.color,
                          item: widget.item,
                          splitViewEnabled: state.enabled,
                          expanded: state.expanded,
                          onZoomTap: context.read<SplitViewCubit>().zoom,
                          onFontSizeTap: onFontSizeTapped,
                          fontSizeIconButtonKey: fontSizeIconButtonKey,
                          onBackTap: widget.showBackButton
                              ? onBackTapped
                              : null,
                        ),
                      );
                    },
                  ),
                  const FloatingSkipButtons(),
                  const FloatingHistoryButtons(),
                  if (shouldShowWebViewBottomSheet)
                    ItemScreenWebView(
                      url: widget.item.url,
                      controller: _webViewController,
                    ),
                  Positioned(
                    bottom: Dimens.zero,
                    left: Dimens.zero,
                    right: Dimens.zero,
                    child: Material(
                      child: ReplyBox(
                        focusNode: focusNode,
                        textEditingController: commentEditingController,
                        onSendTapped: onSendTapped,
                        onChanged: context.read<EditCubit>().onTextChanged,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned.fill(
                  child: ScrollsToTop(
                    child: Scaffold(
                      extendBodyBehindAppBar: true,
                      resizeToAvoidBottomInset: false,
                      appBar: CustomAppBar(
                        context: context,
                        backgroundColor: Theme.of(
                          context,
                        ).canvasColor.withValues(alpha: 0.6),
                        foregroundColor: Theme.of(context).iconTheme.color,
                        item: widget.item,
                        onBackTap: widget.showBackButton ? onBackTapped : null,
                        onFontSizeTap: onFontSizeTapped,
                        fontSizeIconButtonKey: fontSizeIconButtonKey,
                      ),
                      body: Stack(
                        children: <Widget>[
                          const Positioned.fill(
                            child: ItemScreenBackground(
                              indentPadding: _indentPadding,
                              indentLineWidth: _indentLineWidth,
                            ),
                          ),
                          Positioned.fill(
                            child: MainView(
                              topPadding: context.topPadding,
                              indentPadding: _indentPadding,
                              scrollOffsetListener: scrollOffsetListener,
                              commentEditingController:
                                  commentEditingController,
                              preferenceState: context
                                  .read<PreferenceCubit>()
                                  .state,
                              splitViewEnabled: widget.splitViewEnabled,
                              indentLineWidth: _indentLineWidth,
                              onMoreTapped: (Item item, Rect? rect) =>
                                  onMoreTapped(
                                    item,
                                    rect,
                                    parent: widget.item,
                                    onSearchInThreadTapped: () {
                                      context.pop();
                                      context.read<CommentsCubit>()
                                        ..search(item.by)
                                        ..openInThreadSearch?.call();
                                    },
                                    onReplyTapped: () => onReplyTapped(item),
                                  ),
                              onShareTapped: (Item item, Rect? rect) =>
                                  onShareTapped(
                                    item,
                                    rect,
                                    parent: widget.item,
                                  ),
                              onStoryUrlTapped: _webViewController.show,
                              shouldMarkNewComment: widget.shouldMarkNewComment,
                            ),
                          ),
                          const Positioned(
                            left: Dimens.zero,
                            right: Dimens.zero,
                            bottom: Dimens.zero,
                            height: Dimens.pt40,
                            child: DownloadProgressReminder(
                              isDockedAtBottom: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    onScrollsToTop: (_) =>
                        context.read<CommentsCubit>().scrollTo(index: 0),
                  ),
                ),
                const FloatingSkipButtons(),
                const FloatingHistoryButtons(),
                if (shouldShowWebViewBottomSheet)
                  ItemScreenWebView(
                    url: widget.item.url,
                    controller: _webViewController,
                  ),
                Positioned(
                  bottom: Dimens.zero,
                  left: Dimens.zero,
                  right: Dimens.zero,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Palette.black12,
                          blurRadius: Dimens.pt24,
                          offset: Offset(0, -6), // push the shadow upward
                        ),
                      ],
                    ),
                    child: Material(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: ReplyBox(
                        focusNode: focusNode,
                        textEditingController: commentEditingController,
                        onSendTapped: onSendTapped,
                        onChanged: context.read<EditCubit>().onTextChanged,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  void removeReplyBoxFocusOnScroll(double _) {
    focusNode.unfocus();
    if (commentEditingController.text.isEmpty) {
      context.read<EditCubit>().reset();
    }
  }

  void onReplyTapped(Item item) {
    final EditCubit editCubit = context.read<EditCubit>();
    if (item.id != editCubit.state.replyingTo?.id) {
      commentEditingController.clear();
    }
    editCubit.onReplyTapped(item);
  }

  void onFontSizeTapped() {
    const Offset offset = Offset.zero;
    final RenderBox overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final RenderBox? box =
        fontSizeIconButtonKey.currentContext?.findRenderObject() as RenderBox?;

    if (box == null) return;

    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(offset, ancestor: overlay),
        box.localToGlobal(
          box.size.bottomRight(Offset.zero) + offset,
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );

    showMenu<FontSize>(
      context: context,
      position: position,
      color: Theme.of(context).colorScheme.surfaceContainer,
      items: <PopupMenuItem<FontSize>>[
        for (final FontSize fontSize in FontSize.values)
          PopupMenuItem<FontSize>(
            value: fontSize,
            child: Text(
              fontSize.description,
              style: TextStyle(
                fontSize: fontSize.fontSize,
                color:
                    context.read<PreferenceCubit>().state.fontSize == fontSize
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
            onTap: () {
              HapticFeedbackUtils.light();
              context.read<PreferenceCubit>().update(
                FontSizePreference(val: fontSize.index),
              );
            },
          ),
      ],
    );
  }

  void onSendTapped() {
    final AuthBloc authBloc = context.read<AuthBloc>();
    final PostCubit postCubit = context.read<PostCubit>();
    final EditState editState = context.read<EditCubit>().state;
    final Item? replyingTo = editState.replyingTo;
    final Item? itemEdited = editState.itemBeingEdited;

    if (authBloc.state.isLoggedIn) {
      final String text = commentEditingController.text;
      if (text.isEmpty) {
        return;
      }

      if (itemEdited != null) {
        postCubit.edit(text: text, id: itemEdited.id);
      } else if (replyingTo != null) {
        postCubit.post(text: text, to: replyingTo.id);
      }
    } else {
      onLoginTapped();
    }
  }
}
