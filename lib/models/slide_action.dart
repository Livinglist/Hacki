import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;

enum SlideAction {
  upvote(icon: Icons.thumb_up),
  downvote(icon: Icons.thumb_down),
  timeMachine(icon: Icons.av_timer),
  goToParent(icon: Icons.arrow_upward),
  viewProfile(icon: Icons.account_circle),
  searchOnHackerNews(icon: Icons.search),
  searchInThread(icon: Icons.manage_search),
  favorite(icon: Icons.favorite),
  share(icon: FeatherIcons.share),
  viewInBrowser(icon: Icons.open_in_browser),
  reply(icon: Icons.message),
  viewInSeparateThread(icon: Icons.list),
  goToRoot(icon: Icons.vertical_align_top);

  const SlideAction({required this.icon});

  /// The order in which actions are offered to the user, following the
  /// "more" bottom sheet. Preferences store [index], so the declaration
  /// order above must stay append-only.
  static const List<SlideAction> displayOrder = <SlideAction>[
    viewProfile,
    searchOnHackerNews,
    searchInThread,
    reply,
    upvote,
    downvote,
    favorite,
    share,
    viewInSeparateThread,
    viewInBrowser,
    timeMachine,
    goToParent,
    goToRoot,
  ];

  String get description => switch (this) {
    upvote => L10n.current.modelSlideActionUpvote,
    downvote => L10n.current.modelSlideActionDownvote,
    timeMachine => L10n.current.modelSlideActionTimeMachine,
    goToParent => L10n.current.modelSlideActionGoToParent,
    viewProfile => L10n.current.modelSlideActionViewProfile,
    searchOnHackerNews => L10n.current.modelSlideActionSearchOnHackerNews,
    searchInThread => L10n.current.modelSlideActionSearchInThread,
    favorite => L10n.current.modelSlideActionFavorite,
    share => L10n.current.modelSlideActionShare,
    viewInBrowser => L10n.current.modelSlideActionViewInBrowser,
    reply => L10n.current.modelSlideActionReply,
    viewInSeparateThread => L10n.current.modelSlideActionViewInSeparateThread,
    goToRoot => L10n.current.modelSlideActionGoToRoot,
  };
  final IconData icon;

  @override
  String toString() => description;
}
