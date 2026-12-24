part of 'hn_list_cubit.dart';

class HnListState extends Equatable {
  const HnListState({
    this.status = Status.idle,
    this.comments = const <Comment>[],
    this.entries = const <String>[],
    this.page = 1,
    this.hasMore = false,
  });

  final Status status;
  final List<Comment> comments;

  /// Ranked usernames or hex color samples. Comment tabs use [comments].
  final List<String> entries;

  /// The most recently requested page, including a pending or failed request.
  final int page;
  final bool hasMore;

  HnListState withStatus(Status status, {required int page}) => HnListState(
    status: status,
    comments: comments,
    entries: entries,
    page: page,
    hasMore: hasMore,
  );

  @override
  List<Object?> get props => <Object?>[
    status,
    comments,
    entries,
    page,
    hasMore,
  ];
}
