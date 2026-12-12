import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:collection/collection.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/config/router.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/screens/item/widgets/in_thread_search_icon_button.dart'
    show InThreadSearchIconButton;
import 'package:hacki/screens/screens.dart' show ItemScreen, ItemScreenArgs;
import 'package:hacki/screens/widgets/shine_overlay.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rxdart/rxdart.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

part 'comments_state.dart';

final Map<int, Map<int, Comment>> _globalItemIdToPreviousCollapseStates =
    <int, Map<int, Comment>>{};

final Map<int, Story> _globalIdToStoryCache = <int, Story>{};

class CommentsCubit extends Cubit<CommentsState> with Loggable, BuildableMixin {
  CommentsCubit({
    required FilterCubit filterCubit,
    required PreferenceCubit preferenceCubit,
    required bool isOfflineReading,
    required Item item,
    required FetchMode defaultFetchMode,
    required CommentsOrder defaultCommentsOrder,
    CommentCache? commentCache,
    OfflineRepository? offlineRepository,
    HackerNewsRepository? hackerNewsRepository,
    HackerNewsWebRepository? hackerNewsWebRepository,
    CollapseStateCacheRepository? collapseStateCacheRepository,
    AppLifecycleService? appLifecycleService,
    TranslationCubit? translationCubit,
    BlocklistCubit? blocklistCubit,
  }) : _filterCubit = filterCubit,
       _preferenceCubit = preferenceCubit,
       _translationCubit = translationCubit,
       _blocklistCubit = blocklistCubit,
       _commentCache = commentCache ?? locator.get<CommentCache>(),
       _offlineRepository =
           offlineRepository ?? locator.get<OfflineRepository>(),
       _hackerNewsRepository =
           hackerNewsRepository ?? locator.get<HackerNewsRepository>(),
       _hackerNewsWebRepository =
           hackerNewsWebRepository ?? locator.get<HackerNewsWebRepository>(),
       _collapseStateCacheRepository =
           collapseStateCacheRepository ??
           locator.get<CollapseStateCacheRepository>(),
       _appLifecycleService =
           appLifecycleService ?? locator.get<AppLifecycleService>(),
       super(
         CommentsState.init(
           isOfflineReading: isOfflineReading,
           item: item,
           fetchMode: defaultFetchMode,
           order: defaultCommentsOrder,
         ),
       ) {
    final AppLifecycleState? initialAppState = _translationCubit == null
        ? null
        : WidgetsBinding.instance.lifecycleState;
    _areTranslationsPaused =
        initialAppState != null && initialAppState != AppLifecycleState.resumed;
    _appStateSubscription = _appLifecycleService.stream.listen(
      _onAppLifecycleChanged,
    );
    final bool initialHistoryEnabled = _isNavigationHistoryEnabled;
    _historyPreferenceSubscription = _preferenceCubit.stream
        .map((PreferenceState state) => state.areHistoryButtonsEnabled)
        .skipWhile((bool enabled) => enabled == initialHistoryEnabled)
        .distinct()
        .listen(_onHistoryButtonsChanged);
    if (_translationCubit != null) {
      if (_areTranslationsPaused &&
          initialAppState != AppLifecycleState.inactive) {
        _translationCubit.suspend();
      }
      _lastTranslationState = _translationCubit.state;
      _translationSubscription = _translationCubit.stream.listen(
        _onTranslationStateChanged,
      );
      _translationPreferenceSubscription = _preferenceCubit.stream.listen(
        _onTranslationPreferencesChanged,
      );
      _translationBlocklistSubscription = _blocklistCubit?.stream.listen(
        (_) => _queueCommentTranslations(),
      );
      _onTranslationPreferencesChanged(_preferenceCubit.state);
      _queueCommentTranslations();
    }
  }

  /// Global keys mapped to comment ids, this is used primarily in
  /// [InThreadSearchIconButton] to uncollapse the search target
  /// that user tapped on on [ItemScreen].
  final Map<int, GlobalKey> globalKeys = <int, GlobalKey>{};

  /// The id given to the next placeholder for a reply the user has posted.
  /// Placeholders have negative ids so they never clash with real comments.
  static int _nextPendingReplyId = -1;

  /// The ids of the placeholders created by this cubit.
  final Set<int> _pendingReplyIds = <int>{};

  final FilterCubit _filterCubit;
  final PreferenceCubit _preferenceCubit;
  final TranslationCubit? _translationCubit;
  final BlocklistCubit? _blocklistCubit;
  StreamSubscription<TranslationState>? _translationSubscription;
  StreamSubscription<PreferenceState>? _translationPreferenceSubscription;
  StreamSubscription<BlocklistState>? _translationBlocklistSubscription;
  TranslationState? _lastTranslationState;
  final Map<int, Comment> _translationQueue = <int, Comment>{};
  final Map<int, Comment> _loadedTranslationComments = <int, Comment>{};
  final Map<int, Comment> _timeMachineTranslationComments = <int, Comment>{};
  final Set<(int, String, String)> _activeTranslations =
      <(int, String, String)>{};
  bool _isTranslationClosing = false;
  bool _translationPreferencesReady = false;
  String? _translationPreferenceLanguage;
  bool _areTranslationsPaused = false;
  bool _translationRepliesBelongToRoot = true;
  final CommentCache _commentCache;
  final OfflineRepository _offlineRepository;
  final HackerNewsRepository _hackerNewsRepository;
  final HackerNewsWebRepository _hackerNewsWebRepository;
  final CollapseStateCacheRepository _collapseStateCacheRepository;
  final AppLifecycleService _appLifecycleService;
  late final StreamSubscription<AppLifecycleState> _appStateSubscription;
  late final StreamSubscription<bool> _historyPreferenceSubscription;
  void Function()? openInThreadSearch;

  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener =
      ItemPositionsListener.create();

  /// The [StreamSubscription] for stream (both lazy or eager)
  /// fetching comments posted directly to the story.
  StreamSubscription<Comment>? _streamSubscription;
  StreamSubscription<Comment?>? _searchStreamSubscription;

  /// The map of [StreamSubscription] for streams
  /// fetching comments lazily. [int] is the id of parent comment.
  final Map<int, StreamSubscription<Comment>> _streamSubscriptions =
      <int, StreamSubscription<Comment>>{};

  final int _tipIndex = Random().nextInt(12);

  String get currentTips => Constants.tipAt(_tipIndex);

  static const int _webFetchingCmtCountLowerLimit = 5;
  static DateTime? _hackerNewsWebRetryAfterDateTime;

  /// The id of the comment of which the text selection menu is active.
  static int _lockedCommentId = 0;
  Map<int, Comment>? _previousCommentStates;
  double inThreadSearchOffset = 0;

  /// Incremented at the start of each programmatic scroll (and on [close]) so a
  /// superseded scroll does not [ItemScrollController.jumpTo] after a newer
  /// one has already begun.
  int _scrollGeneration = 0;
  int? _activeScrollGeneration;
  int _historyTrackingGeneration = 0;
  NavigationAnchor? _navigationViewport;
  int? _navigationViewportIndex;
  bool _isUserScrolling = false;
  bool _isManualScrollCheckScheduled = false;

  // Consecutive root jumps follow their targets even when a different root
  // remains visible behind the app bar. Resolve by id as comments can move.
  int? _lastRootJumpId;

  int? get _lastRootJumpIndex {
    if (_lastRootJumpId == null) return null;
    final int index = state.comments.indexWhere(
      (Comment comment) => comment.id == _lastRootJumpId && comment.isRoot,
    );
    if (index >= 0) return index;
    _lastRootJumpId = null;
    return null;
  }

  bool get _isNavigationHistoryEnabled =>
      _preferenceCubit.state.areHistoryButtonsEnabled;

  void _onHistoryButtonsChanged(bool enabled) {
    if (isClosed) return;
    _resetManualScrollTracking();
    if (enabled) _establishCurrentHistoryPosition();
  }

  /// Re-enabling history starts from where the user is now, keeping any
  /// positions saved before the controls were disabled.
  void _establishCurrentHistoryPosition() {
    if (!_isNavigationHistoryEnabled ||
        !itemScrollController.isAttached ||
        _activeScrollGeneration != null) {
      return;
    }
    final NavigationAnchor? position = _currentAnchor;
    if (position == null) return;
    if (state.navigationIndex < 0) {
      emit(
        state.copyWith(
          navigationStack: <NavigationAnchor>[position],
          navigationIndex: 0,
        ),
      );
    } else if (!_isAtNavigationAnchor(
      state.navigationStack.elementAt(state.navigationIndex),
    )) {
      emit(state.copyWith(hasScrolledFromNavigation: true));
      _recordScrolledPosition();
    }
    _rememberNavigationViewport();
  }

  bool get hasNewComment => state.comments.any((Comment c) => c.isNew);

  Future<bool> get _shouldFetchFromWeb async {
    final bool isOnWifi = await _isOnWifi;
    final bool isPastRetryAfterDateTime =
        _hackerNewsWebRetryAfterDateTime == null ||
        DateTime.now().isAfter(_hackerNewsWebRetryAfterDateTime!);
    if (isOnWifi && isPastRetryAfterDateTime) {
      return switch (state.item) {
        Story(descendants: final int descendants)
            when descendants > _webFetchingCmtCountLowerLimit =>
          true,
        Comment(kids: final List<int> kids)
            when kids.length > _webFetchingCmtCountLowerLimit =>
          true,
        _ => false,
      };
    } else {
      return isPastRetryAfterDateTime;
    }
  }

  static Future<bool> get _isOnWifi async {
    final List<ConnectivityResult> status = await Connectivity()
        .checkConnectivity();
    return status.contains(ConnectivityResult.wifi);
  }

  @override
  void emit(CommentsState state) => _emitCommentsState(state);

  void _emitCommentsState(
    CommentsState state, {
    Iterable<Comment>? translationChanges,
  }) {
    if (!isClosed) {
      final CommentsState previous = this.state;
      super.emit(state);
      if (_translationCubit == null || _isTranslationClosing) return;
      final bool commentsChanged = !identical(
        previous.comments,
        state.comments,
      );
      final bool rootChanged = !identical(previous.item, state.item);
      if (!rootChanged &&
          (!commentsChanged || (translationChanges?.isEmpty ?? false))) {
        return;
      }
      if (previous.item.id != state.item.id) {
        _timeMachineTranslationComments.clear();
        _translationRepliesBelongToRoot = commentsChanged;
        _queueCommentTranslations();
        return;
      }
      if (commentsChanged) {
        if (translationChanges == null) {
          // Unknown bulk replacements and resets still reconcile every ID.
          _translationRepliesBelongToRoot = true;
          _queueCommentTranslations();
          return;
        }
      }
      if (rootChanged) {
        if (state.item case final Comment root) {
          _replaceTranslationCandidate(root);
        } else if (previous.item is Comment) {
          _translationQueue.remove(previous.item.id);
          _loadedTranslationComments.remove(previous.item.id);
        }
      }
      if (commentsChanged &&
          translationChanges != null &&
          _translationRepliesBelongToRoot) {
        for (final Comment comment in translationChanges) {
          _replaceTranslationCandidate(comment);
        }
      }
      _pumpCommentTranslations();
    }
  }

  void _onTranslationPreferencesChanged(PreferenceState preferences) {
    if (isClosed ||
        _isTranslationClosing ||
        _translationCubit == null ||
        _translationCubit.isClosed) {
      return;
    }
    if (!_translationPreferencesReady) {
      // Preferences load individual booleans before the target language. Wait
      // for the complete saved snapshot instead of applying transient defaults.
      if (preferences.status != Status.success) return;
      _translationPreferencesReady = true;
      _translationPreferenceLanguage = preferences.translationLanguageCode;
      unawaited(
        _translationCubit.initialize(
          targetLanguage: preferences.translationLanguageCode,
          initiallyEnabled: preferences.shouldShowTranslationsAutomatically,
        ),
      );
    } else if (_translationPreferenceLanguage !=
        preferences.translationLanguageCode) {
      _translationPreferenceLanguage = preferences.translationLanguageCode;
      _translationCubit.setTargetLanguage(preferences.translationLanguageCode);
    }
  }

  void _onTranslationStateChanged(TranslationState current) {
    final TranslationState? previous = _lastTranslationState;
    _lastTranslationState = current;
    if (previous == null ||
        previous.available != current.available ||
        previous.enabled != current.enabled ||
        previous.targetLanguage != current.targetLanguage ||
        (previous.failures.isNotEmpty &&
            current.failures.isEmpty &&
            identical(previous.pending, current.pending))) {
      _queueCommentTranslations();
    }
  }

  bool get _canTranslateComments =>
      !isClosed &&
      !_isTranslationClosing &&
      _translationPreferencesReady &&
      !_areTranslationsPaused &&
      _translationCubit != null &&
      !_translationCubit.isClosed &&
      _translationCubit.state.available &&
      _translationCubit.state.enabled &&
      _translationCubit.state.targetLanguage != null;

  bool _isTranslationEligible(Comment comment) =>
      !comment.isPending &&
      !comment.deleted &&
      !comment.dead &&
      !(_blocklistCubit?.state.blocklist.contains(comment.by) ?? false) &&
      comment.text.trim().isNotEmpty &&
      comment.text.isValidCommentText;

  bool _needsTranslation(Comment comment) {
    if (!_canTranslateComments || !_isTranslationEligible(comment)) {
      return false;
    }
    final TranslationState translation = _translationCubit!.state;
    final (int, String) key = (comment.id, translation.targetLanguage!);
    return translation.translationFor(
              commentId: comment.id,
              source: comment.text,
            ) ==
            null &&
        !translation.hasFailed(commentId: comment.id, source: comment.text) &&
        translation.pending[key] != comment.text &&
        !_activeTranslations.contains((
          comment.id,
          translation.targetLanguage!,
          comment.text,
        ));
  }

  /// Keep request work beside the loaded comments, independently of row builds.
  /// Hidden comments and collapsed descendants translate as soon as they load.
  void _queueCommentTranslations() {
    _translationQueue.clear();
    _loadedTranslationComments.clear();
    if (!_canTranslateComments) return;
    final Set<int> primaryIds = <int>{};
    if (state.item case final Comment root) {
      primaryIds.add(root.id);
      _addTranslationCandidate(root);
    }
    if (_translationRepliesBelongToRoot) {
      for (final Comment comment in state.comments) {
        primaryIds.add(comment.id);
        _addTranslationCandidate(comment);
      }
    }
    for (final Comment comment in _timeMachineTranslationComments.values) {
      if (!primaryIds.contains(comment.id)) _addTranslationCandidate(comment);
    }
    _pumpCommentTranslations();
  }

  /// Ancestors can exist only in the comment cache when a thread is loaded
  /// lazily. Keep their translation work owned by this thread's controller.
  void prepareTimeMachineTranslations(Comment comment) {
    if (isClosed || _isTranslationClosing) return;
    if (!_translationRepliesBelongToRoot && comment.id != state.item.id) {
      clearTimeMachineTranslations();
      return;
    }
    final Map<int, Comment> current = <int, Comment>{
      if (_translationRepliesBelongToRoot)
        for (final Comment loaded in state.comments) loaded.id: loaded,
      if (state.item case final Comment root) root.id: root,
    };
    _timeMachineTranslationComments.clear();
    final Set<int> seen = <int>{state.item.id};
    Comment? candidate = comment;
    while (candidate != null && seen.add(candidate.id)) {
      final Comment canonical = current[candidate.id] ?? candidate;
      _timeMachineTranslationComments[canonical.id] = canonical;
      candidate = _commentCache.getComment(canonical.parent);
    }
    _queueCommentTranslations();
  }

  /// Closing the auxiliary view must not keep dispatching cached-only rows.
  void clearTimeMachineTranslations() {
    if (_timeMachineTranslationComments.isEmpty) return;
    _timeMachineTranslationComments.clear();
    if (!isClosed && !_isTranslationClosing) _queueCommentTranslations();
  }

  void _addTranslationCandidate(Comment comment) {
    if (!_isTranslationEligible(comment)) return;
    _loadedTranslationComments[comment.id] = comment;
    if (_needsTranslation(comment)) _translationQueue[comment.id] = comment;
  }

  void _replaceTranslationCandidate(Comment comment) {
    _translationQueue.remove(comment.id);
    _loadedTranslationComments.remove(comment.id);
    if (_canTranslateComments) _addTranslationCandidate(comment);
  }

  void _pumpCommentTranslations() {
    if (!_canTranslateComments) {
      _translationQueue.clear();
      return;
    }
    while (_activeTranslations.length < 2 && _translationQueue.isNotEmpty) {
      final int id = _translationQueue.keys.first;
      final Comment comment = _translationQueue.remove(id)!;
      if (!_needsTranslation(comment)) continue;
      final (int, String, String) request = (
        id,
        _translationCubit!.state.targetLanguage!,
        comment.text,
      );
      _activeTranslations.add(request);
      unawaited(_translateComment(comment, request));
    }
  }

  Future<void> _translateComment(
    Comment comment,
    (int, String, String) request,
  ) async {
    try {
      await _translationCubit!.translate(
        commentId: comment.id,
        source: comment.text,
      );
    } finally {
      _activeTranslations.remove(request);
      // A hide/show or language round trip invalidates the active result while
      // leaving this comment loaded. Recheck only that comment, without
      // rescanning the thread after every successful or failed request.
      final Comment? current = _loadedTranslationComments[comment.id];
      if (current != null && _needsTranslation(current)) {
        _translationQueue[current.id] = current;
      }
      _pumpCommentTranslations();
    }
  }

  Future<void> _initializeCollapseStateCache() async {
    /// Make sure the global cache is initialized.
    if (_preferenceCubit.state.shouldPersistCollapseStateAcrossSessions &&
        _globalItemIdToPreviousCollapseStates.isEmpty) {
      _globalItemIdToPreviousCollapseStates.addAll(
        _collapseStateCacheRepository.cachedItemIdToPreviousStates,
      );
    }

    /// Make sure the local cache is initialized.
    if (_preferenceCubit.state.shouldPreserveCollapseStateAfterScreenExit) {
      _previousCommentStates =
          _globalItemIdToPreviousCollapseStates[state.item.id];
    } else {
      _globalItemIdToPreviousCollapseStates.clear();
    }
  }

  Future<void> init({
    bool shouldOnlyShowTargetComment = false,
    bool shouldUseCommentCacheInMemory = false,
    List<Comment>? targetAncestors,
    AppExceptionHandler? onError,
    bool isFetchingFromWebAllowed = true,
  }) async {
    await _initializeCollapseStateCache();

    final Item item = state.item;

    if (_preferenceCubit.state.shouldPreserveCollapseStateAfterScreenExit) {
      _previousCommentStates = _globalItemIdToPreviousCollapseStates[item.id];
    }

    if (shouldOnlyShowTargetComment && (targetAncestors?.isNotEmpty ?? false)) {
      emit(
        state.copyWith(
          comments: targetAncestors,
          onlyShowTargetComment: true,
          status: CommentsStatus.allLoaded,
          maxLevel: targetAncestors
              ?.map((Comment c) => c.level)
              .sorted((int lhs, int rhs) => lhs.compareTo(rhs))
              .last,
        ),
      );

      _streamSubscription =
          _hackerNewsRepository
              .fetchAllCommentsRecursivelyStream(
                ids: targetAncestors!.last.kids,
                level: targetAncestors.last.level + 1,
              )
              .asyncMap(toBuildableComment)
              .whereNotNull()
              .listen(_onCommentFetched)
            ..onDone(_onDone);

      return;
    }

    _lastRootJumpId = null;
    emit(
      state.copyWith(
        status: CommentsStatus.inProgress,
        comments: <Comment>[],
        matchedComments: <Comment>[],
        inThreadSearchQuery: '',
        currentPage: 0,
      ),
    );

    final Item updatedItem = state.isOfflineReading
        ? item
        : await _hackerNewsRepository
                  .fetchItem(id: item.id)
                  .then(toBuildable)
                  .onError((_, __) => item) ??
              item;
    if (isClosed || state.item.id != item.id) return;

    if (updatedItem is Comment) emit(state.copyWith(item: updatedItem));

    final List<int> kids = _sortKids(updatedItem.kids);

    late final Stream<Comment> commentStream;
    final bool shouldShowCompletionSnackBar =
        item is Story && !state.isOfflineReading;

    if (state.isOfflineReading) {
      commentStream = _offlineRepository.getCachedCommentsStream(ids: kids);
    } else {
      /// Check if we should keep using the comment cache in memory.
      final Story? cachedStory = item is Story
          ? _globalIdToStoryCache[item.id]
          : null;
      bool shouldPrioritizeCache = false;

      /// If there is a cached story and the descendants is same as that of
      /// the updated item, fetch from cache instead.
      if (cachedStory != null &&
          cachedStory.descendants == updatedItem.descendants) {
        logInfo('no updates in story, prioritizing cache fetching.');
        shouldPrioritizeCache = true;
      } else if (updatedItem is Story) {
        logInfo(
          '''first time visiting or updates in story, fetching from remote source.''',
        );
      }

      switch (state.fetchMode) {
        case FetchMode.lazy:
          commentStream = _hackerNewsRepository.fetchCommentsStream(
            ids: kids,
            getFromCache: shouldUseCommentCacheInMemory || shouldPrioritizeCache
                ? _commentCache.getComment
                : null,
          );
        case FetchMode.eager:
          switch (state.order) {
            case CommentsOrder.natural:
              final bool shouldFetchFromWeb = await _shouldFetchFromWeb;
              if (isFetchingFromWebAllowed &&
                  shouldFetchFromWeb &&
                  !shouldPrioritizeCache) {
                logInfo('fetching comments of ${item.id} from web.');
                commentStream = _hackerNewsWebRepository
                    .fetchCommentsStream(updatedItem)
                    .handleError((dynamic e) {
                      _streamSubscription?.cancel();

                      logError(e);

                      switch (e.runtimeType) {
                        case RateLimitedException:
                        case RateLimitedWithFallbackException:
                        case ParsingException:
                          if (_preferenceCubit.state.isDevModeEnabled) {
                            onError?.call(e as AppException);
                          }
                        case TooManyRequestsException:
                          final DateTime retryAfter =
                              (e as TooManyRequestsException).retryAfter;
                          _hackerNewsWebRetryAfterDateTime = retryAfter;
                          logInfo('retry after $retryAfter');
                          if (_preferenceCubit.state.isDevModeEnabled) {
                            onError?.call(e);
                          }
                        default:
                          onError?.call(GenericException(error: e));
                      }

                      emit(state.copyWith(status: CommentsStatus.error));

                      /// If fetching from web failed, fetch using API instead.
                      init(onError: onError, isFetchingFromWebAllowed: false);
                      return;
                    });
              } else {
                logInfo('fetching comments of ${item.id} from API.');
                commentStream = _hackerNewsRepository
                    .fetchAllCommentsRecursivelyStream(
                      ids: kids,
                      getFromCache:
                          shouldUseCommentCacheInMemory || shouldPrioritizeCache
                          ? _commentCache.getComment
                          : null,
                    );
              }
            case CommentsOrder.oldestFirst:
            case CommentsOrder.newestFirst:
              logInfo('fetching comments of ${item.id} from API.');
              commentStream = _hackerNewsRepository
                  .fetchAllCommentsRecursivelyStream(
                    ids: kids,
                    getFromCache:
                        shouldUseCommentCacheInMemory || shouldPrioritizeCache
                        ? _commentCache.getComment
                        : null,
                  );
          }
      }
    }

    _streamSubscription =
        commentStream
            .asyncMap(toBuildableComment)
            .whereNotNull()
            .listen(_onCommentFetched)
          ..onDone(() {
            if (item is Story &&
                state.comments.length >= updatedItem.descendants) {
              _globalIdToStoryCache[item.id] = updatedItem as Story;
              emit(state.copyWith(item: updatedItem));
            }

            _onDone(isCompletionSnackBarEnabled: shouldShowCompletionSnackBar);
          })
          ..onError((_) => emit(state.copyWith(status: CommentsStatus.error)));
  }

  Future<void> refresh({
    required AppExceptionHandler? onError,
    bool fetchFromWeb = true,
  }) async {
    if (state.isOfflineReading) {
      emit(state.copyWith(status: CommentsStatus.allLoaded));
      return;
    } else if (state.status == CommentsStatus.inProgress) {
      return;
    }

    /// Preserve collapse state.
    _preserveCollapseState();

    emit(state.copyWith(status: CommentsStatus.inProgress));

    final Item item = state.item;
    final Item updatedItem =
        await _hackerNewsRepository.fetchItem(id: item.id).then(toBuildable) ??
        item;
    if (isClosed || state.item.id != item.id) return;

    if (updatedItem is Comment) emit(state.copyWith(item: updatedItem));

    /// If descendants has not changed, abort fetching.
    if (item is Story && item.descendants == updatedItem.descendants) {
      if (hasNewComment) {
        final List<Comment> updatedComments = <Comment>[];
        for (final Comment cmt in state.comments) {
          updatedComments.add(cmt.copyWith(isNew: false));
        }

        _emitCommentsState(
          state.copyWith(comments: updatedComments),
          translationChanges: const <Comment>[],
        );
      }

      emit(state.copyWith(status: CommentsStatus.allLoaded));
      return;
    }

    await _streamSubscription?.cancel();

    for (final int id in _streamSubscriptions.keys) {
      await _streamSubscriptions[id]?.cancel();
    }
    _streamSubscriptions.clear();

    _lastRootJumpId = null;
    emit(state.copyWith(comments: <Comment>[], currentPage: 0));

    final List<int> kids = _sortKids(updatedItem.kids);

    late final Stream<Comment> commentStream;

    switch (state.fetchMode) {
      case FetchMode.lazy:
        commentStream = _hackerNewsRepository.fetchCommentsStream(ids: kids);
      case FetchMode.eager:
        switch (state.order) {
          case CommentsOrder.natural:
            final bool shouldFetchFromWeb = await _shouldFetchFromWeb;
            if (fetchFromWeb && shouldFetchFromWeb) {
              logInfo('fetching comments of ${item.id} from web.');
              commentStream = _hackerNewsWebRepository
                  .fetchCommentsStream(updatedItem)
                  .handleError((dynamic e) {
                    logError(e);

                    switch (e.runtimeType) {
                      case RateLimitedException:
                      case RateLimitedWithFallbackException:
                      case ParsingException:
                        if (_preferenceCubit.state.isDevModeEnabled) {
                          onError?.call(e as AppException);
                        }
                      case TooManyRequestsException:
                        final DateTime retryAfter =
                            (e as TooManyRequestsException).retryAfter;
                        _hackerNewsWebRetryAfterDateTime = retryAfter;
                        logInfo('retry after $retryAfter');
                        if (_preferenceCubit.state.isDevModeEnabled) {
                          onError?.call(e);
                        }
                      default:
                        onError?.call(GenericException(error: e));
                    }

                    /// If fetching from web failed, fetch using API instead.
                    emit(
                      state.copyWith(status: CommentsStatus.error, item: item),
                    );
                    refresh(onError: onError, fetchFromWeb: false);
                    return;
                  });
            } else {
              logInfo('fetching comments of ${item.id} from API.');
              commentStream = _hackerNewsRepository
                  .fetchAllCommentsRecursivelyStream(ids: kids);
            }
          case CommentsOrder.oldestFirst:
          case CommentsOrder.newestFirst:
            logInfo('fetching comments of ${item.id} from API.');
            commentStream = _hackerNewsRepository
                .fetchAllCommentsRecursivelyStream(ids: kids);
        }
    }

    _streamSubscription =
        commentStream
            .asyncMap(toBuildableComment)
            .whereNotNull()
            .listen(_onCommentFetched)
          ..onDone(() {
            if (item is Story &&
                state.comments.length >= updatedItem.descendants) {
              _globalIdToStoryCache[item.id] = updatedItem as Story;
              emit(state.copyWith(item: updatedItem));
            }

            _onDone(isCompletionSnackBarEnabled: true);
          })
          ..onError((_) => emit(state.copyWith(status: CommentsStatus.error)));
  }

  void loadAll(Story story) {
    HapticFeedbackUtils.light();
    emit(
      state.copyWith(
        onlyShowTargetComment: false,
        item: story,
        matchedComments: <Comment>[],
      ),
    );
    init();
  }

  /// [comment] is only used for lazy fetching.
  void loadMore({Comment? comment, VoidCallback? onDone}) {
    if (comment == null && state.status == CommentsStatus.inProgress) return;

    switch (state.fetchMode) {
      case FetchMode.lazy:
        if (comment == null) return;
        if (_streamSubscriptions.containsKey(comment.id)) return;

        final int level = comment.level + 1;
        int offset = 0;

        /// Ignoring because the subscription will be cancelled in close()
        // ignore: cancel_subscriptions
        final StreamSubscription<Comment> streamSubscription =
            _hackerNewsRepository
                .fetchCommentsStream(ids: comment.kids)
                .asyncMap(toBuildableComment)
                .whereNotNull()
                .listen((Comment cmt) {
                  globalKeys[cmt.id] = GlobalKey();
                  _commentCache.cacheComment(cmt);

                  final Map<int, Comment> updatedIdToCommentMap =
                      Map<int, Comment>.from(state.idToCommentMap);
                  updatedIdToCommentMap[comment.id] = comment;
                  final Comment loadedComment = cmt.copyWith(level: level);

                  _emitCommentsState(
                    state.copyWith(
                      comments: <Comment>[...state.comments]
                        ..insert(
                          state.comments.indexOf(comment) + offset + 1,
                          loadedComment,
                        ),
                      idToCommentMap: updatedIdToCommentMap,
                      maxLevel: state.maxLevel < level ? level : null,
                    ),
                    translationChanges: <Comment>[loadedComment],
                  );
                  offset++;
                })
              ..onDone(() {
                _streamSubscriptions[comment.id]?.cancel();
                _streamSubscriptions.remove(comment.id);
              })
              ..onError((dynamic e) {
                logError(e);
                _streamSubscriptions[comment.id]?.cancel();
                _streamSubscriptions.remove(comment.id);
              });

        _streamSubscriptions[comment.id] = streamSubscription;
      case FetchMode.eager:
        return;
    }
  }

  void lock(Comment comment) {
    _lockedCommentId = comment.id;
  }

  void unlock() {
    _lockedCommentId = 0;
  }

  bool isCommentLocked(Comment comment) => _lockedCommentId == comment.id;

  void collapse(Comment comment) {
    final List<Comment> comments = <Comment>[...state.comments];
    final int commentIndex = state.comments.indexWhere(
      (Comment c) => c.id == comment.id,
    );
    final int commentLevel = comment.level;
    final Comment updatedComment = comment.copyWith(isCollapsedByUser: true);
    final List<Comment> updatedComments = <Comment>[updatedComment];
    int endIndex = commentIndex + 1;

    if (endIndex >= comments.length) {
      comments.replaceRange(commentIndex, comments.length, updatedComments);
      _emitCommentsState(
        state.copyWith(comments: comments),
        translationChanges: const <Comment>[],
      );
      return;
    }

    for (int i = commentIndex + 1; i < comments.length; i++) {
      Comment curCmt = comments.elementAt(i);
      endIndex = i;
      if (curCmt.level > commentLevel) {
        curCmt = curCmt.copyWith(isHiddenByUser: true);
        updatedComments.add(curCmt);
        if (i == comments.length - 1) {
          endIndex = comments.length;
        }
      } else {
        break;
      }
    }

    comments.replaceRange(commentIndex, endIndex, updatedComments);
    _emitCommentsState(
      state.copyWith(comments: comments),
      translationChanges: const <Comment>[],
    );
  }

  void uncollapse(Comment comment) {
    final List<Comment> comments = <Comment>[...state.comments];
    final int commentIndex = state.comments.indexWhere(
      (Comment c) => c.id == comment.id,
    );
    final int commentLevel = comment.level;
    final Comment updatedComment = comment.copyWith(isCollapsedByUser: false);
    final List<Comment> updatedComments = <Comment>[updatedComment];
    int endIndex = commentIndex + 1;

    if (endIndex >= comments.length) {
      comments.replaceRange(commentIndex, comments.length, updatedComments);
      _emitCommentsState(
        state.copyWith(comments: comments),
        translationChanges: const <Comment>[],
      );
      return;
    }

    final Map<int, bool> localCollapseState = <int, bool>{};
    for (int i = commentIndex + 1; i < comments.length; i++) {
      Comment curCmt = comments.elementAt(i);
      endIndex = i;
      if (curCmt.level > commentLevel) {
        final bool isParentCollapsedOrHidden =
            localCollapseState[curCmt.parent] ?? false;
        final bool shouldBeHidden =
            curCmt.parent != comment.id && isParentCollapsedOrHidden;
        curCmt = curCmt.copyWith(isHiddenByUser: shouldBeHidden);
        localCollapseState[curCmt.id] =
            curCmt.isCollapsedByUser || curCmt.isHiddenByUser;
        updatedComments.add(curCmt);
        if (i == comments.length - 1) {
          endIndex = comments.length;
        }
      } else {
        break;
      }
    }

    comments.replaceRange(commentIndex, endIndex, updatedComments);
    _emitCommentsState(
      state.copyWith(comments: comments),
      translationChanges: const <Comment>[],
    );
  }

  /// Hidden and new comments count.
  (int, int) collapsedCount(Comment comment, {bool countNewComments = false}) {
    final List<Comment> comments = state.comments;
    final int commentIndex = state.comments.indexWhere(
      (Comment c) => c.id == comment.id,
    );
    final int commentLevel = comment.level;
    int count = 0;
    int newCommentsCount = 0;
    for (int i = commentIndex + 1; i < comments.length; i++) {
      final Comment cmt = comments.elementAt(i);
      if (cmt.level > commentLevel) {
        if (countNewComments && cmt.isNew) newCommentsCount++;
        count++;
      } else {
        break;
      }
    }
    return (count, newCommentsCount);
  }

  /// Shows a reply the user has just posted right away, as a placeholder.
  ///
  /// The placeholder only lives in this cubit: it is never cached, a reload
  /// of the thread replaces it with whatever Hacker News returns, and it is
  /// discarded when this cubit is closed.
  ///
  /// Does nothing if [parentId] is not part of this thread.
  Future<void> addPendingReply({
    required int parentId,
    required String text,
    required String author,
  }) async {
    if (state.isOfflineReading) return;

    final bool isReplyToRoot = parentId == state.item.id;
    Comment? parent = state.comments.firstWhereOrNull(
      (Comment c) => c.id == parentId,
    );
    if (parent == null && !isReplyToRoot) return;

    if (parent != null && parent.isCollapsedByUser) {
      uncollapse(parent);
    }

    final BuildableComment? placeholder = await toBuildableComment(
      Comment(
        id: _nextPendingReplyId--,
        time: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        parent: parentId,
        score: 0,
        by: author,
        text: text,
        kids: const <int>[],
        dead: false,
        deleted: false,
        hidden: false,
        level: parent == null ? 0 : parent.level + 1,
        isFromCache: false,
      ),
    );
    if (placeholder == null || isClosed) return;

    /// The thread may have changed while the placeholder was being built.
    final int parentIndex = state.comments.indexWhere(
      (Comment c) => c.id == parentId,
    );
    if (parentIndex == -1 && !isReplyToRoot) return;
    parent = isReplyToRoot ? null : state.comments.elementAt(parentIndex);

    /// A new reply comes first among its siblings, unless the thread is
    /// sorted oldest first, in which case it comes after all of them.
    int index = parentIndex + 1;
    if (state.order == CommentsOrder.oldestFirst) {
      while (index < state.comments.length &&
          state.comments.elementAt(index).level >= placeholder.level) {
        index++;
      }
    }

    _pendingReplyIds.add(placeholder.id);
    globalKeys[placeholder.id] = GlobalKey(
      debugLabel: 'comment_tile_key_${placeholder.id}_under_${state.item.id}',
    );

    _emitCommentsState(
      state.copyWith(
        comments: <Comment>[...state.comments]
          ..insert(
            index,
            placeholder.copyWith(
              isHiddenByUser:
                  parent != null &&
                  (parent.isHiddenByUser || parent.isCollapsedByUser),
            ),
          ),
        maxLevel: state.maxLevel < placeholder.level ? placeholder.level : null,
      ),
      translationChanges: const <Comment>[],
    );

    unawaited(_revealPendingReply(placeholder));
  }

  Future<void> _revealPendingReply(Comment reply) async {
    if (!itemScrollController.isAttached) return;

    _lastRootJumpId = null;
    final int generation = ++_scrollGeneration;
    final Set<int> ancestors = <int>{};
    Comment? ancestor = state.comments.firstWhereOrNull(
      (Comment c) => c.id == reply.parent,
    );
    while (ancestor != null && ancestors.add(ancestor.id)) {
      if (ancestor.isCollapsedByUser) uncollapse(ancestor);
      final int parentId = ancestor.parent;
      ancestor = state.comments.firstWhereOrNull(
        (Comment c) => c.id == parentId,
      );
    }

    // Let the list rebuild with the inserted row before using its indices.
    await SchedulerBinding.instance.endOfFrame;
    if (isClosed ||
        generation != _scrollGeneration ||
        !itemScrollController.isAttached) {
      return;
    }

    final int index = state.comments.indexWhere(
      (Comment c) => c.id == reply.id,
    );
    if (index == -1) return;

    _recordNavigationTo(reply);

    // An animated offscreen scroll builds a second copy of the list, which
    // cannot share the comment GlobalKeys. Jump using the updated list instead.
    // Index zero is the thread header.
    if (_isNavigationHistoryEnabled) _resetManualScrollTracking();
    itemScrollController.jumpTo(index: index + 1, alignment: _jumpAlignment);

    await SchedulerBinding.instance.endOfFrame;
    if (isClosed ||
        generation != _scrollGeneration ||
        !itemScrollController.isAttached) {
      return;
    }

    if (_isNavigationHistoryEnabled) _rememberNavigationViewport();

    final GlobalKey? key = globalKeys[reply.id];
    final BuildContext? context = key?.currentContext;
    if (key != null && context != null && context.mounted) {
      _startShine(context, key);
    }
  }

  /// Discards every placeholder so that none of them outlives this cubit.
  void _purgePendingReplies() {
    if (_pendingReplyIds.isEmpty) return;

    for (final int id in _pendingReplyIds) {
      globalKeys.remove(id);
      CommentsState._isResponseCache.remove(id);
    }
    _pendingReplyIds.clear();

    _emitCommentsState(
      state.copyWith(
        comments: state.comments.where((Comment c) => !c.isPending).toList(),
        matchedComments: state.matchedComments
            .where((Comment c) => !c.isPending)
            .toList(),
      ),
      translationChanges: const <Comment>[],
    );
  }

  /// Shows the new text of a comment the user has just edited.
  Future<void> updateCommentText({
    required int id,
    required String text,
  }) async {
    final Comment? comment = state.item is Comment && state.item.id == id
        ? state.item as Comment
        : state.comments.firstWhereOrNull((Comment c) => c.id == id);
    if (comment == null) return;

    final BuildableComment? updatedComment = await toBuildableComment(
      Comment(
        id: comment.id,
        time: comment.time,
        parent: comment.parent,
        score: comment.score,
        by: comment.by,
        text: text,
        kids: comment.kids,
        dead: comment.dead,
        deleted: comment.deleted,
        hidden: comment.hidden,
        level: comment.level,
        isFromCache: comment.isFromCache,
      ),
    );
    if (updatedComment == null || isClosed) return;

    if (state.item is Comment && state.item.id == id) {
      final Comment current = state.item as Comment;
      emit(
        state.copyWith(
          item: updatedComment.copyWith(
            isHiddenByUser: current.isHiddenByUser,
            isCollapsedByUser: current.isCollapsedByUser,
            isNew: current.isNew,
          ),
        ),
      );
      return;
    }

    final int index = state.comments.indexWhere((Comment c) => c.id == id);
    if (index == -1) return;

    final Comment current = state.comments.elementAt(index);
    final Comment replacement = updatedComment.copyWith(
      isHiddenByUser: current.isHiddenByUser,
      isCollapsedByUser: current.isCollapsedByUser,
      isNew: current.isNew,
    );

    _emitCommentsState(
      state.copyWith(
        comments: <Comment>[...state.comments]..[index] = replacement,
        idToCommentMap: <int, Comment>{
          ...state.idToCommentMap,
          id: replacement,
        },
      ),
      translationChanges: <Comment>[replacement],
    );
  }

  Future<void> loadParentThread() async {
    HapticFeedbackUtils.light();
    emit(state.copyWith(fetchParentStatus: CommentsStatus.inProgress));
    final Item? parent = await _hackerNewsRepository.fetchItem(
      id: state.item.parent,
    );

    if (parent == null) {
      return;
    } else {
      await router.push(
        Paths.item.landing,
        extra: ItemScreenArgs(item: parent),
      );

      emit(state.copyWith(fetchParentStatus: CommentsStatus.loaded));
    }
  }

  Future<void> loadRootThread() async {
    HapticFeedbackUtils.light();
    emit(state.copyWith(fetchRootStatus: CommentsStatus.inProgress));
    final Story? parent = await _hackerNewsRepository
        .fetchParentStory(id: state.item.id)
        .then(toBuildableStory);

    if (parent == null) {
      return;
    } else {
      await router.push(
        Paths.item.landing,
        extra: ItemScreenArgs(item: parent),
      );

      emit(state.copyWith(fetchRootStatus: CommentsStatus.loaded));
    }
  }

  void updateOrder(CommentsOrder? order) {
    if (order == null) return;
    if (state.order == order) return;
    if (state.status == CommentsStatus.inProgress) return;

    // Reloading from the comment cache must retain the current reading state.
    _previousCommentStates = <int, Comment>{
      ...?_previousCommentStates,
      for (final Comment comment in state.comments)
        if (!comment.isPending) comment.id: comment,
    };

    _lastRootJumpId = null;
    HapticFeedbackUtils.selection();
    _streamSubscription?.cancel();
    for (final StreamSubscription<Comment> s in _streamSubscriptions.values) {
      s.cancel();
    }
    _streamSubscriptions.clear();

    emit(
      state.copyWith(
        order: order,
        comments: <Comment>[],
        status: CommentsStatus.inProgress,
      ),
    );

    final Item item = state.item;
    final List<int> kids = _sortKids(item.kids);
    final Stream<Comment> commentStream = _commentCache.getCommentsStream(
      ids: kids,
    );
    _streamSubscription =
        commentStream
            .asyncMap(toBuildableComment)
            .whereNotNull()
            .listen(
              (BuildableComment cmt) =>
                  _onCommentFetched(cmt, persistNewState: true),
            )
          ..onDone(_onDone);
  }

  void updateFetchMode(FetchMode? fetchMode) {
    /// Preserve collapse state.
    _preserveCollapseState();

    if (fetchMode == null) return;
    if (state.fetchMode == fetchMode) return;
    HapticFeedbackUtils.selection();
    _streamSubscription?.cancel();
    for (final StreamSubscription<Comment> s in _streamSubscriptions.values) {
      s.cancel();
    }
    _streamSubscriptions.clear();
    emit(state.copyWith(fetchMode: fetchMode));
    init();
  }

  bool _isCommentOnScreen(Comment comment, {required double alignment}) {
    return itemPositionsListener.itemPositions.value.any(
      (ItemPosition position) =>
          position.index >= 1 &&
          position.index <= state.comments.length &&
          state.comments.elementAt(position.index - 1).id == comment.id &&
          !state.comments.elementAt(position.index - 1).isHiddenByUser &&
          (position.itemLeadingEdge - alignment).abs() <=
              NavigationAnchor.alignmentTolerance,
    );
  }

  /// Jumps to the top comment in [comment]'s branch of the current thread.
  Future<void> scrollToRootComment(Comment comment) async {
    Comment root = comment;
    Comment? parent = state.comments.singleWhereOrNull(
      (Comment c) => c.id == root.parent,
    );
    while (parent != null) {
      root = parent;
      parent = state.comments.singleWhereOrNull(
        (Comment c) => c.id == root.parent,
      );
    }

    // In a separate comment thread, the root is the header at index zero.
    if (state.item is Comment &&
        (root.id == state.item.id || root.parent == state.item.id)) {
      await scrollTo(index: 0, recordNavigation: true);
    } else {
      await scrollToComment(root);
    }
  }

  Future<void> scrollToComment(
    Comment comment, {
    bool isRetrying = false,
    bool recordNavigation = true,
    double alignment = _jumpAlignment,
  }) async {
    /// Find out the index of the comment in the thread.
    final Comment? matchedComment = state.comments.singleWhereOrNull(
      (Comment c) => c.id == comment.id,
    );
    if (matchedComment == null) return;
    final int index = state.comments.indexOf(matchedComment);

    if (!isRetrying && recordNavigation) {
      _recordNavigationTo(matchedComment, alignment: alignment);
    }

    final Future<void> initialScroll = scrollTo(
      index: index + 1,
      alignment: alignment,
      duration: AppDurations.ms300,
    );
    int generation = _scrollGeneration;
    await initialScroll;
    if (isClosed || generation != _scrollGeneration) return;

    /// Find out all of its ancestors, uncollapse them if they
    /// are collapsed.
    Comment? curComment = state.comments.singleWhereOrNull(
      (Comment current) => current.id == matchedComment.id,
    );
    if (curComment == null) return;
    bool unfolded = false;
    while (curComment != null) {
      if (curComment.isCollapsedByUser) {
        uncollapse(curComment);
        unfolded = true;
      }
      curComment = state.comments.singleWhereOrNull(
        (Comment c) => c.id == curComment?.parent,
      );

      if (curComment == null) break;
    }

    if (unfolded) {
      await SchedulerBinding.instance.endOfFrame;
      if (isClosed || generation != _scrollGeneration) return;
      if (!_isCommentOnScreen(comment, alignment: alignment)) {
        // Unfolding ancestors can move the target. Resolve it again by id;
        // positioning must also work before a rendered GlobalKey exists.
        final int targetIndex = state.comments.indexWhere(
          (Comment target) => target.id == matchedComment.id,
        );
        if (targetIndex < 0) return;
        final Future<void> correction = scrollTo(
          index: targetIndex + 1,
          alignment: alignment,
          duration: AppDurations.ms300,
        );
        generation = _scrollGeneration;
        await correction;
        if (isClosed || generation != _scrollGeneration) return;
      }
    }

    final GlobalKey<State<StatefulWidget>>? targetCommentGlobalKey =
        globalKeys[matchedComment.id];
    final BuildContext? targetCommentContext =
        targetCommentGlobalKey?.currentContext;

    /// After uncollapsing all the ancestors,
    /// once again, ensure the target comment is visible.
    /// Then gently flash the widget to
    /// briefly highlight the target comment tile.
    if (targetCommentContext != null) {
      /// Delay here so `itemPositionsListener` can be up to date.
      await Future<void>.delayed(AppDurations.ms300, () async {
        if (isClosed || generation != _scrollGeneration) return;

        /// Make sure the comment tile's leading edge is within an
        /// acceptable view point.
        final bool isCommentOnScreen = _isCommentOnScreen(
          comment,
          alignment: alignment,
        );

        if (kDebugMode) {
          debugPrint('''
target comment is ${comment.id}
target comment is in range? $isCommentOnScreen
index is $index
comments length is ${state.comments.length}            
            ''');
        }

        if (!isCommentOnScreen) {
          final int targetIndex = state.comments.indexWhere(
            (Comment target) => target.id == matchedComment.id,
          );
          if (targetIndex < 0) return;
          final Future<void> correction = scrollTo(
            index: targetIndex + 1,
            alignment: alignment,
            duration: AppDurations.ms300,
          );
          generation = _scrollGeneration;
          await correction;
          if (isClosed || generation != _scrollGeneration) return;

          final bool isCommentOnScreen = _isCommentOnScreen(
            comment,
            alignment: alignment,
          );
          if (!isCommentOnScreen && !isRetrying) {
            await scrollToComment(
              comment,
              isRetrying: true,
              recordNavigation: recordNavigation,
              alignment: alignment,
            );
            return;
          }

          // Keep the same pause after the final corrective scroll.
          await Future<void>.delayed(AppDurations.ms300);
        }

        if (isClosed || generation != _scrollGeneration) return;
        final BuildContext? newTargetCommentContext =
            targetCommentGlobalKey?.currentContext;
        if (targetCommentGlobalKey != null &&
            newTargetCommentContext != null &&
            newTargetCommentContext.mounted) {
          _startShine(newTargetCommentContext, targetCommentGlobalKey);
        }
      });
    }
  }

  Future<void> scrollTo({
    required int index,
    double alignment = 0.0,
    bool recordNavigation = false,
    Duration? duration,
    Curve curve = Curves.linear,
    List<double> opacityAnimationWeights = const <double>[40, 20, 40],
  }) async {
    if (!itemScrollController.isAttached) {
      return;
    }

    _lastRootJumpId = null;

    // Only user-initiated jumps opt in; history replay and layout corrections
    // must not add new stops. Index zero is the thread header.
    if (_isNavigationHistoryEnabled &&
        recordNavigation &&
        index >= 0 &&
        index <= state.comments.length) {
      _recordJump(
        index == 0
            ? NavigationAnchor(itemId: state.item.id, alignment: alignment)
            : NavigationAnchor.forComment(
                state.comments.elementAt(index - 1),
                alignment: alignment,
              ),
      );
    }

    if (_isNavigationHistoryEnabled) _resetManualScrollTracking();
    final int historyGeneration = _historyTrackingGeneration;
    final int generation = ++_scrollGeneration;
    _activeScrollGeneration = generation;
    debugPrint('scrolling to: $index, alignment: $alignment');
    try {
      await itemScrollController.scrollTo(
        index: index,
        alignment: alignment,
        duration: duration ?? AppDurations.ms400,
        curve: curve,
        opacityAnimationWeights: opacityAnimationWeights,
      );
      if (generation != _scrollGeneration || isClosed) return;
      await _reanchorToTopMostVisibleItem(generation);
    } finally {
      if (_activeScrollGeneration == generation) {
        _activeScrollGeneration = null;
      }
    }
    if (!_isNavigationHistoryEnabled) return;
    await SchedulerBinding.instance.endOfFrame;
    if (generation == _scrollGeneration &&
        _isNavigationHistoryEnabled &&
        !isClosed) {
      // Store the measured landing viewport: a short reply above the target
      // can anchor the same position as the target comment itself.
      if (historyGeneration != _historyTrackingGeneration) {
        _establishCurrentHistoryPosition();
      } else {
        _rememberNavigationViewport();
      }
    }
  }

  /// After [ItemScrollController.scrollTo], [ScrollablePositionedList] may
  /// pin a mid-list item as its layout center. Collapse then changes item
  /// heights in the reverse sliver, and the viewport fights the animation.
  /// Jumping to the topmost visible item keeps later size changes in the
  /// trailing sliver so collapse stays smooth.
  Future<void> _reanchorToTopMostVisibleItem(int generation) async {
    await SchedulerBinding.instance.endOfFrame;
    if (generation != _scrollGeneration ||
        isClosed ||
        !itemScrollController.isAttached) {
      return;
    }

    final ItemPosition? anchor = topMostVisibleItem(
      itemPositionsListener.itemPositions.value,
    );
    if (anchor == null || !anchor.itemLeadingEdge.isFinite) {
      return;
    }

    itemScrollController.jumpTo(
      index: anchor.index,
      alignment: anchor.itemLeadingEdge,
    );
  }

  @visibleForTesting
  static ItemPosition? topMostVisibleItem(Iterable<ItemPosition> positions) {
    ItemPosition? topMost;
    for (final ItemPosition position in positions) {
      if (topMost == null || position.index < topMost.index) {
        topMost = position;
      }
    }
    return topMost;
  }

  /// The alignment a comment is scrolled to when the user jumps to it.
  static const double _jumpAlignment = 0.15;

  /// Picks the item that best describes where the user currently is: the
  /// first visible item starting near the top of the viewport, where jumps
  /// land, falling back to the topmost visible item.
  @visibleForTesting
  static ItemPosition? currentAnchorItem(
    Iterable<ItemPosition> positions, {
    required int lastIndex,
  }) {
    final List<ItemPosition> visible = positions
        .where(
          (ItemPosition e) =>
              e.index <= lastIndex &&
              e.itemTrailingEdge > 0 &&
              e.itemLeadingEdge < 1,
        )
        .sorted((ItemPosition a, ItemPosition b) => a.index.compareTo(b.index));

    return visible.firstWhereOrNull(
          (ItemPosition e) =>
              e.itemLeadingEdge >= -0.02 &&
              e.itemLeadingEdge <= _jumpAlignment + 0.02,
        ) ??
        visible.firstOrNull;
  }

  /// Where the user currently is in the thread, or null if nothing is laid
  /// out yet.
  NavigationAnchor? get _currentAnchor => _anchorAt(
    currentAnchorItem(
      itemPositionsListener.itemPositions.value,
      lastIndex: state.comments.length,
    ),
  );

  NavigationAnchor? _anchorAt(ItemPosition? position) {
    if (position == null || !position.itemLeadingEdge.isFinite) {
      return null;
    }

    return NavigationAnchor(
      itemId: position.index == 0
          ? state.item.id
          : state.comments.elementAt(position.index - 1).id,
      alignment: position.itemLeadingEdge,
    );
  }

  void _rememberNavigationViewport() {
    if (!_isNavigationHistoryEnabled) return;
    final ItemPosition? position = currentAnchorItem(
      itemPositionsListener.itemPositions.value,
      lastIndex: state.comments.length,
    );
    _navigationViewport = _anchorAt(position);
    _navigationViewportIndex = position?.index;
  }

  /// Records the user's current position and [comment], which they are
  /// about to jump to, so that they can navigate back and forward between
  /// the two.
  void _recordNavigationTo(
    Comment comment, {
    double alignment = _jumpAlignment,
  }) {
    if (!_isNavigationHistoryEnabled) return;
    _recordJump(NavigationAnchor.forComment(comment, alignment: alignment));
  }

  void _recordJump(NavigationAnchor destination) {
    if (!_isNavigationHistoryEnabled) return;
    _recordScrolledPosition();
    emit(
      state.copyWithNavigation(
        // Different comments can describe the same viewport. A jump that is
        // already at its destination retains that target without another stop.
        from: _isAtNavigationAnchor(destination) ? destination : _currentAnchor,
        to: destination,
      ),
    );
  }

  /// Observes manual thread scrolling without treating animated jumps or
  /// layout corrections as new reading positions.
  bool onThreadScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if ((notification is ScrollStartNotification &&
            notification.dragDetails != null) ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null) ||
        (notification is UserScrollNotification &&
            notification.direction != ScrollDirection.idle)) {
      _lastRootJumpId = null;
      _isUserScrolling = true;
    }

    if (_isUserScrolling && state.navigationIndex >= 0) {
      _scheduleManualScrollCheck();
    }

    if (notification is ScrollEndNotification ||
        (notification is UserScrollNotification &&
            notification.direction == ScrollDirection.idle)) {
      _isUserScrolling = false;
    }
    return false;
  }

  void _scheduleManualScrollCheck() {
    if (!_isNavigationHistoryEnabled ||
        _isManualScrollCheckScheduled ||
        _navigationViewport == null) {
      return;
    }
    _isManualScrollCheckScheduled = true;
    final int generation = _scrollGeneration;
    final int historyGeneration = _historyTrackingGeneration;
    unawaited(
      SchedulerBinding.instance.endOfFrame.then((_) {
        if (historyGeneration != _historyTrackingGeneration) return;
        _isManualScrollCheckScheduled = false;
        if (isClosed ||
            !_isNavigationHistoryEnabled ||
            generation != _scrollGeneration) {
          return;
        }
        final NavigationAnchor? viewport = _navigationViewport;
        if (viewport == null) return;

        int? index = _navigationViewportIndex;
        // Appending comments leaves this index valid. Only search again if
        // an insertion or removal has moved the saved comment.
        if (viewport.itemId == state.item.id) {
          index = 0;
        } else if (index == null ||
            index < 1 ||
            index > state.comments.length ||
            state.comments.elementAt(index - 1).id != viewport.itemId) {
          final int commentIndex = state.comments.indexWhere(
            (Comment comment) => comment.id == viewport.itemId,
          );
          if (commentIndex < 0) {
            _resetManualScrollTracking();
            return;
          }
          index = commentIndex + 1;
        }
        _navigationViewportIndex = index;
        final ItemPosition? position = itemPositionsListener.itemPositions.value
            .firstWhereOrNull(
              (ItemPosition position) => position.index == index,
            );
        final bool hasScrolled =
            position == null ||
            (position.itemLeadingEdge - viewport.alignment).abs() >
                NavigationAnchor.alignmentTolerance;
        if (hasScrolled != state.hasScrolledFromNavigation) {
          emit(state.copyWith(hasScrolledFromNavigation: hasScrolled));
        }
      }),
    );
  }

  void _resetManualScrollTracking() {
    _historyTrackingGeneration++;
    _isManualScrollCheckScheduled = false;
    _isUserScrolling = false;
    _navigationViewport = null;
    _navigationViewportIndex = null;
    if (state.hasScrolledFromNavigation) {
      emit(state.copyWith(hasScrolledFromNavigation: false));
    }
  }

  /// Preserve the stop the user scrolled away from as well as where they
  /// scrolled to, retaining any existing forward positions.
  bool _recordScrolledPosition() {
    if (!_isNavigationHistoryEnabled ||
        !state.hasScrolledFromNavigation ||
        state.navigationIndex < 0) {
      return false;
    }
    final NavigationAnchor? position = _currentAnchor;
    if (position == null) return false;

    final List<NavigationAnchor> stack = List<NavigationAnchor>.of(
      state.navigationStack,
    );
    final int index = state.navigationIndex + 1;
    if (index == stack.length ||
        !_isAtNavigationAnchor(stack.elementAt(index))) {
      stack.insert(index, position);
    }
    emit(
      state.copyWith(
        navigationStack: stack,
        navigationIndex: index,
        hasScrolledFromNavigation: false,
      ),
    );
    return true;
  }

  /// Jumps to the comment at [index] in [CommentsState.comments].
  void _jumpToComment(int index) {
    if (!itemScrollController.isAttached) return;
    _recordNavigationTo(state.comments.elementAt(index));
    final Future<void> jump = scrollTo(
      index: index + 1,
      alignment: _jumpAlignment,
      duration: AppDurations.ms400,
    );
    // scrollTo clears the previous target; remember this one immediately so
    // another button tap can use it before the animation has finished.
    _lastRootJumpId = state.comments.elementAt(index).id;
    unawaited(jump);
  }

  /// Go back to where the user was before their last jump.
  void navigateBack() {
    if (!_isNavigationHistoryEnabled) return;
    if (state.hasScrolledFromNavigation && !_recordScrolledPosition()) {
      // The footer may be the only visible item, with no comment to anchor it.
      _navigateTo(state.navigationIndex);
      return;
    }
    if (state.canNavigateBack) {
      _navigateHistory(-1);
    }
  }

  /// Go to the next recorded position.
  void navigateForward() {
    if (!_isNavigationHistoryEnabled) return;
    _recordScrolledPosition();
    if (state.canNavigateForward) {
      _navigateHistory(1);
    }
  }

  /// Resolves saved comment ids after the thread has changed.
  int? _indexOfNavigationAnchor(NavigationAnchor anchor) {
    if (anchor.itemId == state.item.id) return 0;
    final int index = state.comments.indexWhere(
      (Comment comment) => comment.id == anchor.itemId,
    );
    return index < 0 ? null : index + 1;
  }

  bool _isAtNavigationAnchor(NavigationAnchor anchor, {int? index}) {
    // A new navigation action must supersede an in-flight jump, even if its
    // destination still happens to be visible at the start of that animation.
    if (_activeScrollGeneration != null) return false;
    index ??= _indexOfNavigationAnchor(anchor);
    if (index == null) return false;
    if (anchor.targetComment != null && index > 0) {
      final Comment target = state.comments.elementAt(index - 1);
      if (target.isHiddenByUser || target.isCollapsedByUser) return false;
    }
    final ItemPosition? position = itemPositionsListener.itemPositions.value
        .firstWhereOrNull((ItemPosition position) => position.index == index);
    return position != null &&
        (position.itemLeadingEdge - anchor.alignment).abs() <=
            NavigationAnchor.alignmentTolerance;
  }

  /// Skip entries that would leave the viewport unchanged, including a
  /// different comment anchoring the same reading position.
  void _navigateHistory(int direction) {
    List<NavigationAnchor> stack = state.navigationStack;
    int currentIndex = state.navigationIndex;
    int index = currentIndex + direction;
    int lastSkipped = currentIndex;
    bool removedMissing = false;
    while (index >= 0 && index < stack.length) {
      final NavigationAnchor anchor = stack.elementAt(index);
      final int? itemIndex = _indexOfNavigationAnchor(anchor);
      if (itemIndex == null) {
        // A refreshed thread can remove every remaining candidate. Discard
        // these unusable stops while keeping the cursor on a valid anchor.
        if (!removedMissing) stack = List<NavigationAnchor>.of(stack);
        removedMissing = true;
        stack.removeAt(index);
        if (index < currentIndex) currentIndex--;
        if (index < lastSkipped) lastSkipped--;
        if (direction < 0) index--;
        continue;
      }
      if (!_isAtNavigationAnchor(anchor, index: itemIndex)) {
        if (removedMissing) {
          emit(
            state.copyWith(
              navigationStack: stack,
              navigationIndex: currentIndex,
            ),
          );
        }
        _navigateTo(index);
        return;
      }
      lastSkipped = index;
      index += direction;
    }
    if (removedMissing || lastSkipped != state.navigationIndex) {
      emit(
        state.copyWith(navigationStack: stack, navigationIndex: lastSkipped),
      );
    }
  }

  void _navigateTo(int navigationIndex) {
    final NavigationAnchor anchor = state.navigationStack.elementAt(
      navigationIndex,
    );
    final int? index = _indexOfNavigationAnchor(anchor);
    if (index == null) return;
    emit(state.copyWith(navigationIndex: navigationIndex));

    final Comment? target = anchor.targetComment;
    if (target != null && index > 0) {
      unawaited(
        scrollToComment(
          target,
          recordNavigation: false,
          alignment: anchor.alignment,
        ),
      );
      return;
    }

    unawaited(
      scrollTo(
        index: index,
        alignment: anchor.alignment,
        duration: AppDurations.ms400,
      ),
    );
  }

  /// Scroll to next root level comment.
  void scrollToNextRoot({VoidCallback? onError}) {
    final int totalComments = state.comments.length;
    if (totalComments == 0) {
      if (state.status == CommentsStatus.allLoaded) onError?.call();
      return;
    }
    final int? lastRootIndex = _lastRootJumpIndex;
    final int startIndex;
    if (lastRootIndex != null) {
      startIndex = lastRootIndex + 1;
    } else {
      final List<Comment> onScreenComments = itemPositionsListener
          .itemPositions
          .value
          // The header is also a part of the list view,
          // thus ignoring it here.
          .where((ItemPosition e) => e.index >= 1 && e.itemLeadingEdge > 0.1)
          .sorted(
            (ItemPosition a, ItemPosition b) => a.index.compareTo(b.index),
          )
          .map(
            (ItemPosition e) => e.index <= state.comments.length
                ? state.comments.elementAt(e.index - 1)
                : null,
          )
          .nonNulls
          .toList();

      if (onScreenComments.isEmpty) {
        _jumpToComment(0);
        return;
      }

      final Comment? firstVisibleRootComment = onScreenComments
          .firstWhereOrNull((Comment e) => e.isRoot);

      if (firstVisibleRootComment != null) {
        /// The index of first root level comment visible on screen.
        final int firstVisibleRootCommentIndex = state.comments.indexOf(
          firstVisibleRootComment,
        );
        startIndex = min(firstVisibleRootCommentIndex + 1, totalComments);
      } else {
        final int lastVisibleCommentIndex = state.comments.indexOf(
          onScreenComments.last,
        );
        startIndex = min(lastVisibleCommentIndex + 1, totalComments);
      }
    }

    for (int i = startIndex; i < totalComments; i++) {
      final Comment cmt = state.comments.elementAt(i);
      final bool isIgnored =
          _preferenceCubit.state.areCollapsedCommentsIgnored &&
          cmt.isCollapsedByUser;
      if (!isIgnored && cmt.isRoot && (cmt.deleted || cmt.dead) == false) {
        _jumpToComment(i);
        return;
      }
    }

    if (state.status == CommentsStatus.allLoaded) {
      onError?.call();
    }
  }

  /// Scroll to previous root level comment.
  ///
  /// Calls [onNoPreviousRoot] when there is no eligible root comment above.
  void scrollToPreviousRoot({VoidCallback? onNoPreviousRoot}) {
    if (state.comments.isEmpty) {
      onNoPreviousRoot?.call();
      return;
    }

    final int? lastRootIndex = _lastRootJumpIndex;
    final int firstVisibleIndex;
    if (lastRootIndex != null) {
      firstVisibleIndex = lastRootIndex;
    } else {
      final List<Comment> onScreenComments = itemPositionsListener
          .itemPositions
          .value
          // The header is also a part of the list view,
          // thus ignoring it here.
          .where((ItemPosition e) => e.index >= 1 && e.itemLeadingEdge > 0)
          .sorted(
            (ItemPosition a, ItemPosition b) => a.index.compareTo(b.index),
          )
          .map(
            (ItemPosition e) => e.index <= state.comments.length
                ? state.comments.elementAt(e.index - 1)
                : null,
          )
          .nonNulls
          .toList();

      /// The index of first comment visible on screen.
      firstVisibleIndex = state.comments.indexOf(
        onScreenComments.firstOrNull ?? state.comments.last,
      );
    }
    final int startIndex = firstVisibleIndex - 1;

    for (int i = startIndex; i >= 0; i--) {
      final Comment cmt = state.comments.elementAt(i);
      final bool isIgnored =
          _preferenceCubit.state.areCollapsedCommentsIgnored &&
          cmt.isCollapsedByUser;
      if (!isIgnored && cmt.isRoot && (cmt.deleted || cmt.dead) == false) {
        _jumpToComment(i);
        return;
      }
    }

    onNoPreviousRoot?.call();
  }

  Future<void> search(
    String query, {
    String author = '',
    bool isNewSelected = false,
  }) async {
    await _searchStreamSubscription?.cancel();
    resetSearch();
    emit(
      state.copyWith(
        inThreadSearchQuery: query,
        inThreadSearchAuthor: author,
        inThreadSearchStatus: Status.inProgress,
        isNewInSearchSelected: isNewSelected,
      ),
    );
    _searchStreamSubscription =
        _searchStream(
            query,
            author: author,
            isNewSelected: isNewSelected,
          ).listen((Comment? comment) {
            emit(
              state.copyWith(
                matchedComments: <Comment>[
                  ...state.matchedComments,
                  if (comment != null) comment,
                ],
              ),
            );
          })
          ..onDone(() {
            emit(state.copyWith(inThreadSearchStatus: Status.success));
          });
  }

  Stream<Comment?> _searchStream(
    String query, {
    String author = '',
    bool isNewSelected = false,
  }) async* {
    late bool Function(Comment cmt) conditionSatisfied;
    final String lowercaseQuery = query.toLowerCase();
    bool newCommentsSelector(Comment cmt) => !isNewSelected || cmt.isNew;
    if (query.isEmpty && author.isEmpty) {
      if (isNewSelected) {
        conditionSatisfied = newCommentsSelector;
      } else {
        return;
      }
    } else if (author.isEmpty) {
      conditionSatisfied = (Comment cmt) =>
          newCommentsSelector(cmt) &&
          (cmt.by.toLowerCase().contains(lowercaseQuery) ||
              cmt.text.toLowerCase().contains(lowercaseQuery));
    } else if (query.isEmpty) {
      conditionSatisfied = (Comment cmt) =>
          newCommentsSelector(cmt) && cmt.by == author;
    } else {
      conditionSatisfied = (Comment cmt) =>
          newCommentsSelector(cmt) &&
          cmt.text.toLowerCase().contains(lowercaseQuery) &&
          cmt.by == author;
    }

    for (final int i in 0.to(state.comments.length, inclusive: false)) {
      final Comment cmt = state.comments.elementAt(i);
      if (conditionSatisfied(cmt)) {
        final Comment comment = state.comments.elementAt(i);
        final BuildableComment? buildableComment = await toBuildableComment(
          comment,
          withHighlightedText: query,
        );
        yield buildableComment;
      }
    }
  }

  void resetSearch() => emit(
    state.copyWith(
      matchedComments: <Comment>[],
      inThreadSearchQuery: '',
      inThreadSearchAuthor: '',
      inThreadSearchStatus: Status.idle,
    ),
  );

  void _preserveCollapseState() {
    if (state.status == CommentsStatus.inProgress) return;

    _previousCommentStates ??= <int, Comment>{};

    for (final Comment e in state.comments) {
      if (e.isPending) continue;
      _previousCommentStates?[e.id] = e.copyWithOnlyCollapseState();
    }

    if (_previousCommentStates != null) {
      _globalItemIdToPreviousCollapseStates
          .putIfAbsent(state.item.id, () => <int, Comment>{})
          .addAll(_previousCommentStates ?? <int, Comment>{});

      if (_preferenceCubit.state.shouldPersistCollapseStateAcrossSessions) {
        unawaited(
          _collapseStateCacheRepository.saveStoryStates(
            state.item.id,
            _previousCommentStates!,
          ),
        );
      }

      if (!_preferenceCubit.state.shouldPreserveCollapseStateAfterScreenExit) {
        _globalItemIdToPreviousCollapseStates.clear();
      }
    }
  }

  List<int> _sortKids(List<int> kids) {
    switch (state.order) {
      case CommentsOrder.natural:
        return kids;
      case CommentsOrder.newestFirst:
        return kids.sorted((int a, int b) => b.compareTo(a));
      case CommentsOrder.oldestFirst:
        return kids.sorted((int a, int b) => a.compareTo(b));
    }
  }

  void _onDone({bool isCompletionSnackBarEnabled = false}) {
    _streamSubscription?.cancel();
    _streamSubscription = null;

    logInfo('loading of ${state.item.id} is complete.');
    emit(state.copyWith(status: CommentsStatus.allLoaded));

    final bool isFirstTimeReading = !_globalItemIdToPreviousCollapseStates
        .containsKey(state.item.id);
    if (isCompletionSnackBarEnabled && !isFirstTimeReading) {
      final int newCommentsCount = state.comments
          .where((Comment c) => c.isNew)
          .length;
      if (newCommentsCount > 0) {
        HapticFeedbackUtils.success();
        final bool isWebViewBottomSheetEnabled =
            _preferenceCubit.state.isWebViewBottomSheetEnabled;
        final BuildContext? rootContext = navigatorKey.currentContext;
        if (rootContext == null) return;
        rootContext.showSnackBar(
          persist: false,
          duration: AppDurations.fiveSeconds,
          content:
              '{count, plural, =1{1 new comment fetched.} '
                      'other{{count} new comments fetched.}}'
                  .i18nWith(<String, Object>{'count': newCommentsCount}),
          label: openInThreadSearch == null ? null : 'Search'.i18n,
          isFloating: isWebViewBottomSheetEnabled,
          bottomPadding: isWebViewBottomSheetEnabled
              ? MediaQuery.of(rootContext).size.height - Dimens.pt240
              : null,
          action: openInThreadSearch == null
              ? null
              : () {
                  resetSearch();
                  search('', isNewSelected: true);
                  openInThreadSearch?.call();
                },
        );
      }
    }
  }

  void _onCommentFetched(
    BuildableComment? comment, {
    bool persistNewState = false,
  }) {
    if (comment != null) {
      final Comment? prevState = _previousCommentStates?[comment.id];
      final int parentIndex = state.comments.indexWhere(
        (Comment c) => c.id == comment?.parent,
      );
      final bool isCommentValid = !(comment.dead || comment.deleted);
      if (parentIndex > -1) {
        final Comment parent = state.comments.elementAt(parentIndex);

        comment = comment.copyWith(
          isCollapsedByUser: prevState?.isCollapsedByUser,
          isHiddenByUser: parent.isHiddenByUser || parent.isCollapsedByUser,
          isNew:
              isCommentValid &&
              _previousCommentStates != null &&
              prevState == null,
        );
      } else if ((_previousCommentStates?.isNotEmpty ?? false) &&
          prevState == null) {
        final Comment? parent = _previousCommentStates?[comment.parent];
        if (parent == null) {
          comment = comment.copyWith(isNew: isCommentValid);
        } else {
          comment = comment.copyWith(
            isHiddenByUser: parent.isCollapsedByUser || parent.isHiddenByUser,
            isNew: isCommentValid,
          );
        }
        _previousCommentStates?[comment.id] = comment;
      } else {
        comment = comment.copyWith(
          isCollapsedByUser: prevState?.isCollapsedByUser,
          isHiddenByUser: prevState?.isHiddenByUser,
          isNew: persistNewState ? prevState?.isNew : false,
        );
      }

      globalKeys[comment.id] = GlobalKey(
        debugLabel: 'comment_tile_key_${comment.id}_under_${state.item.id}',
      );
      _commentCache.cacheComment(comment);

      // Hide comment that matches any of the filter keywords.
      final bool hidden = _filterCubit.state.keywords.any(
        (String keyword) => comment!.text.toLowerCase().contains(keyword),
      );
      final List<Comment> updatedComments = <Comment>[
        ...state.comments,
        comment.copyWith(hidden: hidden),
      ];

      final Map<int, Comment> updatedIdToCommentMap = Map<int, Comment>.from(
        state.idToCommentMap,
      );
      updatedIdToCommentMap[comment.id] = comment;

      _emitCommentsState(
        state.copyWith(
          maxLevel: state.maxLevel < comment.level ? comment.level : null,
          comments: updatedComments,
          idToCommentMap: updatedIdToCommentMap,
        ),
        translationChanges: <Comment>[updatedComments.last],
      );
    }
  }

  void _onAppLifecycleChanged(AppLifecycleState appState) {
    if (isClosed || _isTranslationClosing) return;
    if (appState == AppLifecycleState.inactive) _preserveCollapseState();
    final bool wasPaused = _areTranslationsPaused;
    _areTranslationsPaused = appState != AppLifecycleState.resumed;
    if (_areTranslationsPaused) {
      _translationQueue.clear();
      // A permission sheet can make the app inactive without interrupting its
      // active translation. Invalidate requests only after entering background.
      if (appState != AppLifecycleState.inactive) _translationCubit?.suspend();
    } else if (wasPaused) {
      _translationCubit?.resume();
      _queueCommentTranslations();
    }
  }

  @override
  Future<void> close() async {
    _isTranslationClosing = true;
    _translationQueue.clear();
    _loadedTranslationComments.clear();
    _timeMachineTranslationComments.clear();
    await _translationSubscription?.cancel();
    await _translationPreferenceSubscription?.cancel();
    await _translationBlocklistSubscription?.cancel();
    _historyTrackingGeneration++;
    await _historyPreferenceSubscription.cancel();
    await _streamSubscription?.cancel();
    for (final StreamSubscription<Comment> s in _streamSubscriptions.values) {
      await s.cancel();
    }
    await _searchStreamSubscription?.cancel();
    await _appStateSubscription.cancel();
    _scrollGeneration++;
    _purgePendingReplies();
    _preserveCollapseState();
    await super.close();
  }

  static void _startShine(
    BuildContext targetContext,
    GlobalKey targetGlobalKey,
  ) {
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => ShineOverlay(
        targetKey: targetGlobalKey,
        onDone: () => entry
          ..remove()
          ..dispose(),
      ),
    );

    Overlay.of(targetContext).insert(entry);
  }

  @override
  String get logIdentifier => 'CommentsCubit';
}
