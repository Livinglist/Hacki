import 'package:equatable/equatable.dart';
import 'package:html/dom.dart';

/// Remote settings shared by Hacki and the standalone parser checker.
final class RemoteConfigState extends Equatable {
  const RemoteConfigState({required this.data});

  const RemoteConfigState.init() : data = const <String, dynamic>{};

  /// Validates a complete download before applying any changes. Older caches
  /// may lack keys introduced since the user's last launch.
  factory RemoteConfigState.fromJson(
    Map<String, dynamic> json, {
    bool requireComplete = true,
  }) {
    final Map<String, String> values = <String, String>{};
    final Element probe = Element.tag('div')..append(Element.tag('a'));
    // Ignore keys added by newer releases so old clients still get fixes.
    for (final String key in _keys) {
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
    return RemoteConfigState(data: Map<String, dynamic>.unmodifiable(values));
  }

  final Map<String, dynamic> data;

  String get storySelector => getString(
    key: 'storySelector',
    fallback: '''#hnmain > tbody > tr > td > table > tbody > .athing''',
  );

  String get subtextSelector => getString(
    key: 'subtextSelector',
    fallback: '''#hnmain > tbody > tr > td > table > tbody > tr > .subtext''',
  );

  String get titlelineSelector => getString(
    key: 'titlelineSelector',
    fallback: '''.title > .titleline > a''',
  );

  String get pointSelector =>
      getString(key: 'pointSelector', fallback: '''.subline > .score''');

  String get userSelector => getString(
    key: 'userSelector',
    fallback: '''.subline > a[href^="user?id="]''',
  );

  String get ageSelector =>
      getString(key: 'ageSelector', fallback: '''.subline > .age''');

  String get cmtCountSelector =>
      getString(key: 'cmtCountSelector', fallback: '''.subline > a''');

  String get moreLinkPrimarySelector =>
      getString(key: 'moreLinkPrimarySelector', fallback: 'a.morelink');

  // Older releases use this key for the fallback when a.morelink is absent.
  String get moreLinkSelector => getString(
    key: 'moreLinkSelector',
    fallback:
        '#hnmain > tbody > tr:nth-child(3) > td > table > tbody '
        '> tr > td.title > a',
  );

  String get athingComtrSelector => getString(
    key: 'athingComtrSelector',
    fallback: '''#hnmain > tbody > tr > td > table > tbody > .athing.comtr''',
  );

  String get commentTextSelector => getString(
    key: 'commentTextSelector',
    fallback:
        '''td > table > tbody > tr > td.default > div.comment > div.commtext''',
  );

  String get commentHeadSelector => getString(
    key: 'commentHeadSelector',
    fallback: '''td > table > tbody > tr > td.default > div > span > a''',
  );

  String get commentAgeSelector => getString(
    key: 'commentAgeSelector',
    fallback:
        '''td > table > tbody > tr > td.default > div > span > span.age''',
  );

  String get commentIndentSelector => getString(
    key: 'commentIndentSelector',
    fallback: '''td > table > tbody > tr > td.ind''',
  );

  String get widgetStorySelector => getString(
    key: 'widgetStorySelector',
    fallback: '#hnmain tr.athing[id]:not(.comtr)',
  );

  String get userFallbackSelector =>
      getString(key: 'userFallbackSelector', fallback: 'a[href^="user?id="]');

  String get ageFallbackSelector =>
      getString(key: 'ageFallbackSelector', fallback: '.age');

  String get listCommentSelector =>
      getString(key: 'listCommentSelector', fallback: '.athing');

  String get listCommentTextSelector =>
      getString(key: 'listCommentTextSelector', fallback: '.commtext');

  String get listCommentParentSelector => getString(
    key: 'listCommentParentSelector',
    fallback: '.navs > a[href^="item?id="]',
  );

  String get listCommentAgeSelector =>
      getString(key: 'listCommentAgeSelector', fallback: '.age');

  String get listCommentAuthorSelector => getString(
    key: 'listCommentAuthorSelector',
    fallback: '.comhead a[href^="user?id="]',
  );

  String get favoriteSelector =>
      getString(key: 'favoriteSelector', fallback: '#hnmain .athing');

  String get loginLinkSelector => getString(
    key: 'loginLinkSelector',
    fallback: '.pagetop a[href^="login"]',
  );

  String get commentHeaderSelector =>
      getString(key: 'commentHeaderSelector', fallback: '.comhead');

  /// Literal text in the comment header when showdead is enabled.
  String get deadMarker => getString(key: 'deadMarker', fallback: '[dead]');

  String get flagLinkSelector => getString(
    key: 'flagLinkSelector',
    fallback: 'a[href^="flag?"], a[href^="/flag?"]',
  );

  String get formSelector => getString(key: 'formSelector', fallback: 'form');

  String get hiddenInputSelector =>
      getString(key: 'hiddenInputSelector', fallback: "input[type='hidden']");

  String getString({required String key, String fallback = ''}) {
    return data[key] as String? ?? fallback;
  }

  bool getBool({required String key, bool fallback = false}) {
    return data[key] as bool? ?? fallback;
  }

  int getInt({required String key, int fallback = 0}) {
    return data[key] as int? ?? fallback;
  }

  RemoteConfigState copyWith({Map<String, dynamic>? data}) {
    return RemoteConfigState(data: data ?? this.data);
  }

  @override
  List<Object?> get props => <Object?>[data];

  static const Set<String> _keys = <String>{
    'athingComtrSelector',
    'commentTextSelector',
    'commentHeadSelector',
    'commentAgeSelector',
    'commentIndentSelector',
    'storySelector',
    'widgetStorySelector',
    'subtextSelector',
    'titlelineSelector',
    'pointSelector',
    'userSelector',
    'ageSelector',
    'cmtCountSelector',
    'moreLinkSelector',
    'moreLinkPrimarySelector',
    'userFallbackSelector',
    'ageFallbackSelector',
    'listCommentSelector',
    'listCommentTextSelector',
    'listCommentParentSelector',
    'listCommentAgeSelector',
    'listCommentAuthorSelector',
    'favoriteSelector',
    'loginLinkSelector',
    'commentHeaderSelector',
    'deadMarker',
    'flagLinkSelector',
    'formSelector',
    'hiddenInputSelector',
  };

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
