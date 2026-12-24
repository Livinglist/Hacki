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

  /// The subtitle shown in Tab Settings.
  ///
  /// Uses the [Hacker News Lists](https://news.ycombinator.com/lists) wording
  /// where available. Top, New, Ask and Show have no entries there.
  String get description => switch (this) {
    top => 'Current front page submissions'.i18n,
    best => 'Highest-voted recent links'.i18n,
    latest => 'The newest submissions'.i18n,
    ask => 'Ask HN (text) posts with at least a few points'.i18n,
    show => 'Show HN posts with at least a few points'.i18n,
    pool => 'Links selected for a second chance at the front page'.i18n,
    front => 'Front page submissions for a given day (e.g. 2016-06-20)'.i18n,
    highlights => 'Particularly good comments from over the years'.i18n,
    showNew => 'The newest Show HN posts'.i18n,
    askNew => 'The newest Ask HN (text) posts'.i18n,
    bestComments => 'Highest-voted recent comments'.i18n,
    active => 'Most active current discussions'.i18n,
    noobStories => 'Submissions from new accounts'.i18n,
    noobComments => 'Comments from new accounts'.i18n,
    classic => 'Frontpage as voted by ancient accounts'.i18n,
    whoIsHiring => 'Monthly "Who Is Hiring" threads'.i18n,
    launches => 'Launches of YC startups'.i18n,
  };
}
