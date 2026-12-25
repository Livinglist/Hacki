import 'package:html/dom.dart';

/// Hacker News markup shared by the app and the standalone parser checker.
base class HnSelectors {
  const HnSelectors() : data = defaults;

  /// Require all known keys for downloads. An older cache can lack keys
  /// introduced after the user last opened the app.
  HnSelectors.fromJson(Map<String, dynamic> json, {bool requireComplete = true})
    : data = _validate(json, requireComplete: requireComplete);

  final Map<String, String> data;

  static const Map<String, String> defaults = <String, String>{
    'athingComtrSelector':
        '#hnmain > tbody > tr > td > table > tbody > .athing.comtr',
    'commentTextSelector':
        'td > table > tbody > tr > td.default > div.comment > div.commtext',
    'commentHeadSelector':
        'td > table > tbody > tr > td.default > div > span > a',
    'commentAgeSelector':
        'td > table > tbody > tr > td.default > div > span > span.age',
    'commentIndentSelector': 'td > table > tbody > tr > td.ind',
    'storySelector': '#hnmain > tbody > tr > td > table > tbody > .athing',
    'widgetStorySelector': '#hnmain tr.athing[id]:not(.comtr)',
    'subtextSelector':
        '#hnmain > tbody > tr > td > table > tbody > tr > .subtext',
    'titlelineSelector': '.title > .titleline > a',
    'pointSelector': '.subline > .score',
    'userSelector': '.subline > a[href^="user?id="]',
    'ageSelector': '.subline > .age',
    'cmtCountSelector': '.subline > a',
    // Keep the original JSON key for the fallback used by older releases.
    'moreLinkSelector':
        '#hnmain > tbody > tr:nth-child(3) > td > table > tbody '
        '> tr > td.title > a',
    'moreLinkPrimarySelector': 'a.morelink',
    'userFallbackSelector': 'a[href^="user?id="]',
    'ageFallbackSelector': '.age',
    'listCommentSelector': '.athing',
    'listCommentTextSelector': '.commtext',
    'listCommentParentSelector': '.navs > a[href^="item?id="]',
    'listCommentAgeSelector': '.age',
    'listCommentAuthorSelector': '.comhead a[href^="user?id="]',
    'favoriteSelector': '#hnmain .athing',
    'loginLinkSelector': '.pagetop a[href^="login"]',
    'commentHeaderSelector': '.comhead',
    'deadMarker': '[dead]',
    'flagLinkSelector': 'a[href^="flag?"], a[href^="/flag?"]',
    'formSelector': 'form',
    'hiddenInputSelector': "input[type='hidden']",
  };

  String get athingComtrSelector => data['athingComtrSelector']!;
  String get commentTextSelector => data['commentTextSelector']!;
  String get commentHeadSelector => data['commentHeadSelector']!;
  String get commentAgeSelector => data['commentAgeSelector']!;
  String get commentIndentSelector => data['commentIndentSelector']!;
  String get storySelector => data['storySelector']!;
  String get widgetStorySelector => data['widgetStorySelector']!;
  String get subtextSelector => data['subtextSelector']!;
  String get titlelineSelector => data['titlelineSelector']!;
  String get pointSelector => data['pointSelector']!;
  String get userSelector => data['userSelector']!;
  String get ageSelector => data['ageSelector']!;
  String get cmtCountSelector => data['cmtCountSelector']!;
  String get moreLinkSelector => data['moreLinkSelector']!;
  String get moreLinkPrimarySelector => data['moreLinkPrimarySelector']!;
  String get userFallbackSelector => data['userFallbackSelector']!;
  String get ageFallbackSelector => data['ageFallbackSelector']!;
  String get listCommentSelector => data['listCommentSelector']!;
  String get listCommentTextSelector => data['listCommentTextSelector']!;
  String get listCommentParentSelector => data['listCommentParentSelector']!;
  String get listCommentAgeSelector => data['listCommentAgeSelector']!;
  String get listCommentAuthorSelector => data['listCommentAuthorSelector']!;
  String get favoriteSelector => data['favoriteSelector']!;
  String get loginLinkSelector => data['loginLinkSelector']!;
  String get commentHeaderSelector => data['commentHeaderSelector']!;

  /// Literal text in the comment header when the user has showdead enabled.
  String get deadMarker => data['deadMarker']!;

  String get flagLinkSelector => data['flagLinkSelector']!;
  String get formSelector => data['formSelector']!;
  String get hiddenInputSelector => data['hiddenInputSelector']!;

  static Map<String, String> _validate(
    Map<String, dynamic> json, {
    required bool requireComplete,
  }) {
    final Map<String, String> values = <String, String>{};
    final Element probe = Element.tag('div')..append(Element.tag('a'));
    // Ignore keys added by newer releases so old clients still get fixes.
    for (final String key in defaults.keys) {
      if (!requireComplete && !json.containsKey(key)) continue;
      final Object? raw = json[key];
      // Bound the work done by the selector parser at startup.
      if (raw is! String || raw.length > 512 || raw.trim().isEmpty) {
        throw FormatException('Invalid or missing value for $key.');
      }
      final String value = raw.trim();
      // Jsoup treats the right side of ~= as a regular expression, unlike
      // the CSS word match used by the app.
      if (key == 'widgetStorySelector' && value.contains('~=')) {
        throw FormatException('Unsupported attribute operator for $key.');
      }
      if (key != 'deadMarker') {
        try {
          if (!_selector.hasMatch(value)) throw const FormatException();
          probe.querySelectorAll(value);
        } on Object {
          throw FormatException('Invalid CSS selector for $key.');
        }
      }
      values[key] = value;
    }
    if (values.isEmpty) {
      throw const FormatException('No Hacker News selectors found.');
    }
    return Map<String, String>.unmodifiable(<String, String>{
      ...defaults,
      ...values,
    });
  }

  // package:html accepts some incomplete selectors and only evaluates
  // pseudo-classes on matching nodes. Limit the input to the CSS subset
  // used for HN, then exercise the same selector engine used on real pages.
  static const String _name = r'[a-zA-Z_-][\w-]*';
  static const String _attribute =
      '\\[$_name'
      r'''(?:\s*[*^$|~]?=\s*(?:"[^"]*"|'[^']*'|[\w-]+))?\]''';
  static const String _pseudo =
      r':(?:first-child|last-child|only-child|nth-child\(\d+\)|empty|root|link'
      '|not\\([.#]?$_name\\))';
  static const String _qualifier = '(?:[.#]$_name|$_attribute|$_pseudo)';
  static const String _compound = '(?:(?:$_name|\\*)$_qualifier*|$_qualifier+)';
  static final RegExp _selector = RegExp(
    '^$_compound(?:'
    r'(?:\s*[>+~,]\s*|\s+)'
    '$_compound)*'
    r'$',
  );
}
