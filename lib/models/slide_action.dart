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
    upvote => 'modelSlideActionUpvote'.i18n,
    downvote => 'modelSlideActionDownvote'.i18n,
    timeMachine => 'modelSlideActionTimeMachine'.i18n,
    goToParent => 'modelSlideActionGoToParent'.i18n,
    viewProfile => 'modelSlideActionViewProfile'.i18n,
    searchOnHackerNews => 'modelSlideActionSearchOnHackerNews'.i18n,
    searchInThread => 'modelSlideActionSearchInThread'.i18n,
    favorite => 'modelSlideActionFavorite'.i18n,
    share => 'modelSlideActionShare'.i18n,
    viewInBrowser => 'modelSlideActionViewInBrowser'.i18n,
    reply => 'modelSlideActionReply'.i18n,
    viewInSeparateThread => 'modelSlideActionViewInSeparateThread'.i18n,
    goToRoot => 'modelSlideActionGoToRoot'.i18n,
  };
  final IconData icon;

  @override
  String toString() => description;
}
