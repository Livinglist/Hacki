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
    upvote => 'Upvote'.i18n,
    downvote => 'Downvote'.i18n,
    timeMachine => 'Time Machine'.i18n,
    goToParent => 'Go to parent'.i18n,
    viewProfile => 'View profile'.i18n,
    searchOnHackerNews => 'Search on HN'.i18n,
    searchInThread => 'Search in thread'.i18n,
    favorite => 'Favorite'.i18n,
    share => 'Share'.i18n,
    viewInBrowser => 'View in browser'.i18n,
    reply => 'Reply'.i18n,
    viewInSeparateThread => 'View in separate thread'.i18n,
    goToRoot => 'Go to root'.i18n,
  };
  final IconData icon;

  @override
  String toString() => description;
}
