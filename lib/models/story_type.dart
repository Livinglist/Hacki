import 'package:hacki/l10n/l10n.dart';

/// A Hacker News list that can occupy a home tab.
///
/// [isStoryList] determines which view displays the list. [isWebOnly]
/// determines how to fetch it. For example, [pool] uses the regular story
/// view even though only the website publishes its list of stories.
enum StoryType {
  top('', apiPathParam: 'topstories'),
  best('best', apiPathParam: 'beststories'),
  latest('newest', apiPathParam: 'newstories'),
  ask('ask', apiPathParam: 'askstories'),
  show('show', apiPathParam: 'showstories'),
  pool('pool'),
  front('front'),
  highlights('highlights', isStoryList: false),
  showNew('shownew'),
  askNew('asknew'),
  bestComments('bestcomments', isStoryList: false),
  active('active'),
  noobStories('noobstories'),
  noobComments('noobcomments', isStoryList: false),
  classic('classic'),
  whoIsHiring('submitted?id=whoishiring'),
  launches('launches');

  const StoryType(
    this.webPathParam, {
    this.apiPathParam,
    this.isStoryList = true,
  });

  /// The five initial tabs, in the order used by legacy numeric preferences.
  ///
  /// Each saved digit indexes this list. Adding a new choice to the enum
  /// leaves the meaning of existing digits and the number of slots intact.
  static const List<StoryType> defaultTabs = <StoryType>[
    top,
    best,
    latest,
    ask,
    show,
  ];

  /// The path and optional query relative to the Hacker News home page.
  final String webPathParam;

  /// The API endpoint for the list of story IDs, if one exists.
  final String? apiPathParam;

  /// Whether the list contains stories eligible for offline downloads.
  final bool isStoryList;

  /// Whether the list must load from the website even in API mode.
  ///
  /// Individual items can still be fetched by ID through the API.
  bool get isWebOnly => apiPathParam == null;

  String get label => switch (this) {
    top => 'TOP'.i18n,
    best => 'BEST'.i18n,
    latest => 'NEW'.i18n,
    ask => 'ASK'.i18n,
    show => 'SHOW'.i18n,
    pool => 'POOL'.i18n,
    front => 'FRONT'.i18n,
    highlights => 'HIGHLIGHTS'.i18n,
    showNew => 'NEW SHOW'.i18n,
    askNew => 'NEW ASK'.i18n,
    bestComments => 'BEST COMMENTS'.i18n,
    active => 'ACTIVE'.i18n,
    noobStories => 'NOOB STORIES'.i18n,
    noobComments => 'NOOB COMMENTS'.i18n,
    classic => 'CLASSIC'.i18n,
    whoIsHiring => 'HIRING'.i18n,
    launches => 'LAUNCHES'.i18n,
  };

  /// The subtitle that explains the feed behind each short tab label.
  String get description => switch (this) {
    top => 'Stories on the Hacker News front page'.i18n,
    best => 'Recent stories with the most votes'.i18n,
    latest => 'All submissions, newest first'.i18n,
    ask =>
      'Ask HN questions that have earned enough points to appear here.'.i18n,
    show =>
      'Show HN projects that have earned enough points to appear here.'.i18n,
    pool => 'Stories given a second chance at the front page'.i18n,
    front => 'Daily archive of front page stories'.i18n,
    highlights => 'Standout comments from over the years'.i18n,
    showNew => _newSubmissions('Show HN', show),
    askNew => _newSubmissions('Ask HN', ask),
    bestComments => 'Most upvoted comments in the last 48 hours'.i18n,
    active => 'The most active discussions right now'.i18n,
    noobStories => 'Stories from new accounts'.i18n,
    noobComments => 'Comments from new accounts'.i18n,
    classic => 'The front page as voted by longtime users'.i18n,
    whoIsHiring => 'Monthly threads for employers and job seekers'.i18n,
    launches => 'Product launches from Y Combinator startups'.i18n,
  };

  // Keep the Hacker News feed name and use the app's localized tab label.
  static String _newSubmissions(String feed, StoryType tab) =>
      'All {feed} submissions, newest first, including those that haven’t '
              'earned enough points to appear in {tab}.'
          .i18nWith(<String, Object>{'feed': feed, 'tab': tab.label});
}
