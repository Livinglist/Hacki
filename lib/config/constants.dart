import 'package:hacki/extensions/extensions.dart';

abstract class Constants {
  static const String hackiFirstCommitLink =
      'https://github.com/Livinglist/Hacki/tree/fe3e343ed9a9ebb4f608384e0aa64d0f1b19685d';
  static const String endUserAgreementLink =
      'https://github.com/Livinglist/Hacki/blob/master/assets/eula.md';
  static const String privacyPolicyLink =
      'https://github.com/Livinglist/Hacki/blob/master/assets/privacy_policy.md';
  static const String hackerNewsLogoLink =
      'https://pbs.twimg.com/profile_images/469397708986269696/iUrYEOpJ_400x400.png';
  static const String portfolioLink = 'https://github.com/Livinglist';
  static const String githubLink = 'https://github.com/Livinglist/Hacki';
  static const String appStoreLink =
      'https://apps.apple.com/us/app/hacki/id1602043763?action=write-review';
  static const String googlePlayLink =
      'https://play.google.com/store/apps/details?id=com.jiaqifeng.hacki&hl=en_US&gl=US';
  static const String sponsorLink = 'https://github.com/sponsors/Livinglist';
  static const String spotifyLink = 'https://open.spotify.com/user/livinglist';
  static const String guidelineLink =
      'https://news.ycombinator.com/newsguidelines.html';
  static const String githubIssueLink =
      '$githubLink/issues/new?title=Found+a+bug+in+Hacki&body=Please+describe+the+problem.';
  static const String wikipediaDomain = 'wikipedia.org';
  static const String wiktionaryDomain = 'wiktionary.org';
  static const String hackerNewsHomepageLink = 'https://news.ycombinator.com/';
  static const String hackerNewsItemLinkPrefix =
      'https://news.ycombinator.com/item?id=';
  static const String supportEmail = 'georgefung98@gmail.com';

  static const String _imagePath = 'assets/images';
  static const String _videoPath = 'assets/videos';
  static const String hackerNewsLogoPath = '$_imagePath/hacker_news_logo.png';
  static const String hackiIconPath = '$_imagePath/hacki_icon.png';
  static const String commentTileLeftSlidePath =
      '$_imagePath/comment_tile_left_slide.png';
  static const String commentTileRightSlidePath =
      '$_imagePath/comment_tile_right_slide.png';
  static const String commentTileTopTapPath =
      '$_imagePath/comment_tile_top_tap.png';
  static const String shareImageHintsFirstPath =
      '$_imagePath/share_image_hint_1.png';
  static const String shareImageHintsSecondPath =
      '$_imagePath/share_image_hint_2.png';
  static const String itemScreenTimeMachineTipsPath =
      '$_videoPath/item_screen_time_machine.mp4';

  static const String logFilename = 'hacki_log.txt';
  static const String previousLogFileName = 'old_hacki_log.txt';

  static const String desktopUserAgent =
      '''Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.10 Safari/605.1.1''';
  static const String iphoneUserAgent =
      '''Mozilla/5.0 (iPhone; CPU iPhone OS 18_3_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3.1 Mobile/15E148 Safari/604.1''';
  static const String androidUserAgent =
      'Mozilla/5.0 (Linux; Android 16) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/146.0.7680.178 Mobile Safari/537.36';

  static String get tips => tipAt(null);

  static int get tipCount => _itemTips.length;

  static String tipAt(int? index) {
    final List<String> tips = _itemTips;
    return index == null ? tips.randomlyPicked! : tips[index];
  }

  static List<String> get _itemTips => <String>[
    'Swipe right on story title to vote or share'.i18n,
    'Long press on story title to copy its article URL'.i18n,
    'Long press on any link in comment or story to copy'.i18n,
    'Long press and select text in comment to search on HN'.i18n,
    'Tap a comment in Time Machine to jump to it in the thread'.i18n,
    'Customize slide actions in Settings → Thread'.i18n,
    'Text preview on collapsed comment can be turned off '
            'in settings'
        .i18n,
    'Use lazy fetching to fetch only the root level '
            'comments'
        .i18n,
    'Turn on True Dark Mode in settings to use black '
            'background'
        .i18n,
    'Download stories in settings to read stories offline'.i18n,
    'Open any Hacker News links in Hacki via the system '
            'share menu'
        .i18n,
    'Swipe right on a comment and tap the dots icon to '
            'search for the poster within the thread or across HN'
        .i18n,
    'Disabling `Mark Read Stories` in settings will '
            'clear your existing read history'
        .i18n,
    "What's beyond the universe?".i18n,
    catGalleryTip,
  ];

  static final String happyFace = <String>[
    '(๑•̀ㅂ•́)و✧',
    '( ͡• ͜ʖ ͡•)',
    '( ͡~ ͜ʖ ͡°)',
    '٩(˘◡˘)۶',
    '(─‿‿─)',
    '(¬‿¬)',
  ].randomlyPicked!;

  static final String sadFace = <String>[
    'ಥ_ಥ',
    '(╯°□°）╯︵ ┻━┻',
    r'¯\_(ツ)_/¯',
    '( ͡° ͜ʖ ͡°)',
    '(Θ︹Θ)',
    '( ˘︹˘ )',
    '(ㆆ_ㆆ)',
    'ʕ•́ᴥ•̀ʔっ',
    '(ㆆ_ㆆ)',
  ].randomlyPicked!;

  static const String catGalleryTip =
      'Long press to see the cutest cat in the world';
  static const String galleryVideo = '$_videoPath/tile_13.mp4';
  static const String galleryVideoPreview = '$_imagePath/tile_13.webp';
  static const List<String> galleryTiles = <String>[
    '$_imagePath/tile_01.webp',
    '$_imagePath/tile_02.webp',
    '$_imagePath/tile_03.webp',
    '$_imagePath/tile_04.webp',
    '$_imagePath/tile_05.webp',
    '$_imagePath/tile_06.webp',
    '$_imagePath/tile_07.webp',
    '$_imagePath/tile_08.webp',
    '$_imagePath/tile_09.webp',
    '$_imagePath/tile_10.webp',
    '$_imagePath/tile_11.webp',
    '$_imagePath/tile_12.webp',
  ];

  // Keep these random About phrases in their original languages.
  static final String magicWord = <String>[
    'Seek The Light',
    '1577712900',
    '37.83195° N, 122.47774° W',
    '1 Corinthians 13:4-8',
    'Get Everybody Moving',
    'WALK ON WATER',
    '天空沒有極限',
    '''就算一刻洩氣別要捨棄 人若沒有夢這生似死''',
    'Enjoy it while it lasts',
    'There is no fear in love',
    'Life is too short, carpe diem',
    "DON'T PANIC",
    catGalleryTip,
  ].randomlyPicked!;

  static String get errorMessage => 'Something went wrong...{face}'.i18nWith(
    <String, Object>{'face': sadFace},
  );
  static String get loginErrorMessage =>
      'Failed to log in {face}, this could happen if '
              'your account requires a CAPTCHA, please try '
              'logging in inside a browser to see if this is '
              'the case, if so, you may try logging in here '
              'again later after CAPTCHA is no longer needed.'
          .i18nWith(<String, Object>{'face': sadFace});

  static String favicon(String url, {int size = 32}) {
    final Uri uri = Uri.parse(url);
    final String host = uri.host;
    return 'https://www.google.com/s2/favicons?domain=$host&sz=$size';
  }
}

abstract class RegExpConstants {
  static const String linkSuffix = r'(\)|]|,|\*)(.)*$';
  static const String number = '[0-9]+';
}

abstract class AppDurations {
  static const Duration ms100 = Duration(milliseconds: 100);
  static const Duration ms200 = Duration(milliseconds: 200);
  static const Duration ms300 = Duration(milliseconds: 300);
  static const Duration ms400 = Duration(milliseconds: 400);
  static const Duration ms500 = Duration(milliseconds: 500);
  static const Duration ms600 = Duration(milliseconds: 600);
  static const Duration ms800 = Duration(milliseconds: 800);
  static const Duration oneSecond = Duration(seconds: 1);
  static const Duration oneAndHalfSeconds = Duration(milliseconds: 1500);
  static const Duration twoSeconds = Duration(seconds: 2);
  static const Duration threeSeconds = Duration(seconds: 3);
  static const Duration fourSeconds = Duration(seconds: 4);
  static const Duration fiveSeconds = Duration(seconds: 5);
  static const Duration tenSeconds = Duration(seconds: 10);
  static const Duration sec30 = Duration(seconds: 30);
  static const Duration oneMinute = Duration(minutes: 1);
  static const Duration twoMinutes = Duration(minutes: 2);
  static const Duration threeMinutes = Duration(minutes: 3);
  static const Duration fiveMinutes = Duration(minutes: 5);

  static const Duration commentExpansion = ms300;
}

abstract class HeroTags {
  static const String progressReminderHeroTag =
      'mobile_download_progress_reminder';
  static const String progressReminderTextHeroTag =
      'mobile_download_progress_reminder_text';
}

abstract class SnackBarMessages {
  static String get storyPinned => 'Added to Pins.'.i18n;
  static String get storyUnpinned => 'Removed from Pins.'.i18n;

  static String get notLoggedInNoVoting =>
      'Not logged in, no voting! (;｀O´)o'.i18n;
  static String get noVotingOnYourOwnComment =>
      'No voting on your own post! (;｀O´)o'.i18n;
  static String get karmalyBroke =>
      "You can't downvote because you are karmaly broke.".i18n;
  static String get voteSubmitted => 'Vote submitted.'.i18n;
  static String get voteCanceled => 'Vote canceled.'.i18n;
}
