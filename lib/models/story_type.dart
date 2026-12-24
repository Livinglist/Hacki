import 'package:hacki/l10n/l10n.dart';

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
  leaders('leaders', isStoryList: false),
  topColors('topcolors', isStoryList: false),
  whoIsHiring('submitted?id=whoishiring'),
  launches('launches');

  const StoryType(
    this.webPathParam, {
    this.apiPathParam,
    this.isStoryList = true,
  });

  // The order also defines the indices used in legacy tab preferences.
  static const List<StoryType> defaultTabs = <StoryType>[
    top,
    best,
    latest,
    ask,
    show,
  ];

  final String webPathParam;
  final String? apiPathParam;
  final bool isStoryList;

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
    leaders => 'LEADERS'.i18n,
    topColors => 'COLORS'.i18n,
    whoIsHiring => 'HIRING'.i18n,
    launches => 'LAUNCHES'.i18n,
  };
}
