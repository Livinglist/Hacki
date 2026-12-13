part of 'comments_cubit.dart';

enum CommentsStatus { idle, inProgress, loaded, allLoaded, error }

/// The row a newly built comment list is laid out from.
///
/// The comment list is rebuilt whenever [revision] changes, placing the row
/// at [index] with its top at [alignment], a fraction of the viewport height.
class ThreadListAnchor extends Equatable {
  const ThreadListAnchor({
    required this.revision,
    required this.index,
    required this.alignment,
  });

  static const ThreadListAnchor initial = ThreadListAnchor(
    revision: 0,
    index: 0,
    alignment: 0,
  );

  final int revision;
  final int index;
  final double alignment;

  @override
  List<Object?> get props => <Object?>[revision, index, alignment];
}

class CommentsState extends Equatable {
  const CommentsState({
    required this.item,
    required this.comments,
    required this.matchedComments,
    required this.idToCommentMap,
    required this.status,
    required this.fetchParentStatus,
    required this.fetchRootStatus,
    required this.order,
    required this.fetchMode,
    required this.onlyShowTargetComment,
    required this.isOfflineReading,
    required this.currentPage,
    required this.inThreadSearchQuery,
    required this.inThreadSearchAuthor,
    required this.inThreadSearchStatus,
    required this.isNewInSearchSelected,
    required this.maxLevel,
    required this.navigationStack,
    required this.navigationIndex,
    required this.hasScrolledFromNavigation,
    required this.listAnchor,
  });

  CommentsState.init({
    required this.isOfflineReading,
    required this.item,
    required this.fetchMode,
    required this.order,
  }) : comments = <Comment>[],
       matchedComments = <Comment>[],
       idToCommentMap = <int, Comment>{},
       status = CommentsStatus.idle,
       fetchParentStatus = CommentsStatus.idle,
       fetchRootStatus = CommentsStatus.idle,
       onlyShowTargetComment = false,
       currentPage = 0,
       inThreadSearchQuery = '',
       inThreadSearchAuthor = '',
       inThreadSearchStatus = Status.idle,
       isNewInSearchSelected = false,
       maxLevel = 0,
       navigationStack = <NavigationAnchor>[],
       navigationIndex = -1,
       hasScrolledFromNavigation = false,
       listAnchor = ThreadListAnchor.initial;

  final Item item;
  final List<Comment> comments;
  final Map<int, Comment> idToCommentMap;
  final CommentsStatus status;
  final CommentsStatus fetchParentStatus;
  final CommentsStatus fetchRootStatus;
  final CommentsOrder order;
  final FetchMode fetchMode;
  final bool onlyShowTargetComment;
  final bool isOfflineReading;
  final int currentPage;
  final String inThreadSearchQuery;
  final String inThreadSearchAuthor;
  final Status inThreadSearchStatus;
  final bool isNewInSearchSelected;
  final int maxLevel;

  /// The positions the user has jumped from and to in this thread, in
  /// navigation order.
  final List<NavigationAnchor> navigationStack;

  /// The index in [navigationStack] of the position the user is currently
  /// at, or -1 when nothing has been recorded.
  final int navigationIndex;

  /// Manual scrolling has moved away from the current recorded stop.
  final bool hasScrolledFromNavigation;

  /// Where the comment list starts each time it is rebuilt.
  final ThreadListAnchor listAnchor;

  bool get canNavigateBack => navigationIndex > 0 || hasScrolledFromNavigation;

  bool get canNavigateForward =>
      navigationIndex >= 0 && navigationIndex < navigationStack.length - 1;

  /// Original comments matching the displayed text or author, in thread order.
  final List<Comment> matchedComments;

  CommentsState copyWith({
    Item? item,
    List<Comment>? comments,
    List<Comment>? matchedComments,
    Map<int, Comment>? idToCommentMap,
    CommentsStatus? status,
    CommentsStatus? fetchParentStatus,
    CommentsStatus? fetchRootStatus,
    CommentsOrder? order,
    FetchMode? fetchMode,
    bool? onlyShowTargetComment,
    bool? isOfflineReading,
    int? currentPage,
    String? inThreadSearchQuery,
    String? inThreadSearchAuthor,
    Status? inThreadSearchStatus,
    bool? isNewInSearchSelected,
    int? maxLevel,
    List<NavigationAnchor>? navigationStack,
    int? navigationIndex,
    bool? hasScrolledFromNavigation,
    ThreadListAnchor? listAnchor,
  }) {
    return CommentsState(
      item: item ?? this.item,
      comments: comments ?? this.comments,
      matchedComments: matchedComments ?? this.matchedComments,
      fetchParentStatus: fetchParentStatus ?? this.fetchParentStatus,
      fetchRootStatus: fetchRootStatus ?? this.fetchRootStatus,
      status: status ?? this.status,
      order: order ?? this.order,
      fetchMode: fetchMode ?? this.fetchMode,
      onlyShowTargetComment:
          onlyShowTargetComment ?? this.onlyShowTargetComment,
      isOfflineReading: isOfflineReading ?? this.isOfflineReading,
      currentPage: currentPage ?? this.currentPage,
      inThreadSearchQuery: inThreadSearchQuery ?? this.inThreadSearchQuery,
      inThreadSearchAuthor: inThreadSearchAuthor ?? this.inThreadSearchAuthor,
      inThreadSearchStatus: inThreadSearchStatus ?? this.inThreadSearchStatus,
      idToCommentMap: idToCommentMap ?? this.idToCommentMap,
      isNewInSearchSelected:
          isNewInSearchSelected ?? this.isNewInSearchSelected,
      maxLevel: maxLevel ?? this.maxLevel,
      navigationStack: navigationStack ?? this.navigationStack,
      navigationIndex: navigationIndex ?? this.navigationIndex,
      hasScrolledFromNavigation:
          hasScrolledFromNavigation ?? this.hasScrolledFromNavigation,
      listAnchor: listAnchor ?? this.listAnchor,
    );
  }

  /// Records a jump from [from], where the user currently is, to [to].
  ///
  /// The measured origin refreshes reading-position stops, while explicit
  /// comment destinations are retained. Manual scrolling is recorded separately
  /// before the next jump so its starting stop survives.
  ///
  /// A new jump keeps earlier stops and discards forward positions. Replaying
  /// history or recording manual scrolling does not use this method.
  CommentsState copyWithNavigation({
    required NavigationAnchor to,
    NavigationAnchor? from,
  }) {
    final List<NavigationAnchor> stack = navigationStack
        .take(navigationIndex + 1)
        .toList();
    int index = navigationIndex;

    // Even an explicit jump to the current comment clears forward history.
    if (from?.isSamePosition(to) ?? false) {
      if (to.targetComment != null) {
        if (index < 0) {
          stack.add(to);
          index = 0;
        } else {
          stack[index] = to;
        }
        return copyWith(navigationStack: stack, navigationIndex: index);
      }
      return stack.length == navigationStack.length
          ? this
          : copyWith(navigationStack: stack);
    }

    if (from != null) {
      if (index < 0) {
        stack.insert(0, from);
        index = 0;
      } else if (stack.elementAt(index).targetComment == null) {
        if (index > 0 &&
            stack.elementAt(index - 1).itemId == from.itemId &&
            stack.elementAt(index).itemId != from.itemId) {
          // Keep the earlier stop when the user scrolled back to it.
          stack.insert(++index, from);
        } else {
          // Refresh reading-position stops, keeping explicit targets intact.
          stack[index] = from;
        }
      }
    }

    if (index < 0 || !stack.elementAt(index).isSamePosition(to)) {
      index++;
      stack.insert(index, to);
    }

    return copyWith(navigationStack: stack, navigationIndex: index);
  }

  Set<int> get commentIds => comments.map((Comment e) => e.id).toSet();

  static final Map<int, bool> _isResponseCache = <int, bool>{};

  bool isResponse(Comment comment) {
    if (_isResponseCache.containsKey(comment.id)) {
      return _isResponseCache[comment.id]!;
    }

    if (comment.isRoot) {
      _isResponseCache[comment.id] = false;
      return false;
    }
    final Comment? precedingComment = idToCommentMap[comment.parent];
    if (precedingComment == null) {
      _isResponseCache[comment.id] = false;
      return false;
    } else if (item.id == precedingComment.parent && item.by == comment.by) {
      _isResponseCache[comment.id] = true;
      return true;
    } else if (idToCommentMap[precedingComment.parent]?.by == comment.by) {
      _isResponseCache[comment.id] = true;
      return true;
    } else {
      _isResponseCache[comment.id] = false;
      return false;
    }
  }

  @override
  List<Object?> get props => <Object?>[
    item,
    status,
    fetchParentStatus,
    fetchRootStatus,
    order,
    fetchMode,
    onlyShowTargetComment,
    isOfflineReading,
    currentPage,
    comments,
    matchedComments,
    inThreadSearchQuery,
    inThreadSearchAuthor,
    inThreadSearchStatus,
    idToCommentMap,
    isNewInSearchSelected,
    maxLevel,
    navigationStack,
    navigationIndex,
    hasScrolledFromNavigation,
    listAnchor,
  ];
}
