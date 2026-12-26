import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:dio/dio.dart';
import 'package:html/dom.dart' hide Comment;
import 'package:html/parser.dart';

// Share the app's selectors and parser without requiring Flutter.
// ignore: avoid_relative_lib_imports
import '../../lib/cubits/remote_config/remote_config_state.dart';
// ignore: avoid_relative_lib_imports
import '../../lib/utils/html_utils.dart';

final Dio dio = Dio();

Future<void> main(List<String> arguments) async {
  final ArgParser parser = ArgParser()
    ..addFlag('fixtures-only', negatable: false)
    ..addOption('github-token', abbr: 't');
  final ArgResults args = parser.parse(arguments);

  _verifyLineBreaks();
  final RemoteConfigState selectors =
      await _loadSelectors('remote-config.json');
  if (args['fixtures-only'] as bool) {
    await _loadSelectors('remote-config-dev.json');
    return;
  }

  final String? token =
      args['github-token'] as String? ?? Platform.environment['GITHUB_TOKEN'];

  // The expected text of the first comment in the live thread.
  const String text = '''
What does it say about the world we live in where blogs do more basic journalism than CNN? All that one would have had to do is read the report actually provided.

I don't think I'm being too extreme when I say that, apart from maybe PBS, there is no reputable source of news in America. If you don't believe me, pick a random story, watch it as it gets rewritten a million times through Reuters, then check back on the facts of the story one year later. A news story gets twisted to promote some narrative that will sell papers, and when the facts of the story are finally verified (usually not by the news themselves, but lawyers or courts or whoever), the story is dropped and never reported on again.

Again, if the only thing a reporter had to do was read the report to find the facts of the case to verify what is and isn't true, what the fuck is even the point of a news agency?''';

  // Fetch the live thread to detect changes to the Hacker News markup.
  const String itemBaseUrl = 'https://news.ycombinator.com/item?id=';
  const Map<String, String> headers = <String, String>{
    'accept': '*/*',
    'user-agent':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_1_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.1 Mobile/15E148 Safari/604.1',
  };
  const int itemId = 11536543;
  final Uri url = Uri.parse('$itemBaseUrl$itemId');
  final Options option = Options(headers: headers, persistentConnection: true);
  final Response<String> response = await dio.getUri<String>(
    url,
    options: option,
  );

  final String data = response.data ?? '';
  final Document document = parse(data);
  final Element? row = document.querySelector(selectors.athingComtrSelector);
  if (row == null) throw StateError('No comment from Hacker News.');
  final Element? body = row.querySelector(selectors.commentTextSelector);
  final String parsedText = HtmlUtils.parseHtml(body?.innerHtml ?? '');

  if (parsedText == text) {
    if (document.querySelector(selectors.loginLinkSelector) == null) {
      throw StateError('Missing login link on the anonymous thread page.');
    }
    _verifyCommentMetadata(row, selectors);
    print('Live comment matched.');
    await _verifyLists(selectors, option);
    return;
  }
  if (token != null && token.isNotEmpty) {
    await createGithubIssue(
      token: token,
      expectedText: text,
      resultText: parsedText,
    );
  }
  throw StateError(
    'Live comment mismatch.\nExpected:\n$text\nActual:\n$parsedText',
  );
}

Future<RemoteConfigState> _loadSelectors(String fileName) async {
  // Scheduled runs check the config served from master. Pull requests check
  // their own assets offline, before those changes reach the app.
  print('Validating $fileName.');
  final File file = File.fromUri(
    Platform.script.resolve('../../assets/$fileName'),
  );
  final Object? json = jsonDecode(await file.readAsString());
  if (json is! Map<String, dynamic>) {
    throw FormatException('Expected a JSON object in $fileName.');
  }
  return RemoteConfigState.fromJson(json);
}

void _verifyCommentMetadata(Element row, RemoteConfigState selectors) {
  // The known first comment is live. Deleted comments elsewhere in the
  // thread may lack an author.
  if (row.querySelector(selectors.commentHeaderSelector) == null) {
    throw StateError('Missing comment header.');
  }
  final Element? author = row.querySelector(selectors.commentHeadSelector);
  if (author == null || author.text.trim().isEmpty) {
    throw StateError('Missing comment author.');
  }
  final Element? age = row.querySelector(selectors.commentAgeSelector);
  final String? timestamp = age?.attributes['title']?.split(' ').first;
  if (timestamp == null || DateTime.tryParse(timestamp) == null) {
    throw StateError('Missing or invalid comment timestamp.');
  }
  final Element? indent = row.querySelector(selectors.commentIndentSelector);
  if (int.tryParse(indent?.attributes['indent'] ?? '') != 0) {
    throw StateError('Expected a top-level comment.');
  }
}

Future<void> _verifyLists(RemoteConfigState selectors, Options options) async {
  Future<Document> fetch(String path) async {
    final Response<String> response = await dio.get<String>(
      'https://news.ycombinator.com/$path',
      options: options,
    );
    return parse(response.data ?? '');
  }

  final Document news = await fetch('news');
  final List<Element> stories = news.querySelectorAll(selectors.storySelector);
  bool has(Element row, String selector, [String? fallback]) =>
      row.querySelector(selector) != null ||
      (fallback != null && row.querySelector(fallback) != null);

  if (!stories.any(
    (Element row) =>
        int.tryParse(row.id) != null && has(row, selectors.titlelineSelector),
  )) {
    throw StateError('Missing story IDs or titles.');
  }
  if (!news.querySelectorAll(selectors.widgetStorySelector).any(
        (Element row) => int.tryParse(row.id) != null,
      )) {
    throw StateError('Missing widget story IDs.');
  }
  // Some submissions, such as jobs, have no author or score.
  final List<Element> metadata =
      news.querySelectorAll(selectors.subtextSelector);
  if (!metadata.any(
    (Element row) =>
        has(row, selectors.pointSelector) &&
        has(row, selectors.userSelector, selectors.userFallbackSelector) &&
        has(row, selectors.ageSelector, selectors.ageFallbackSelector) &&
        has(row, selectors.cmtCountSelector),
  )) {
    throw StateError('Missing story metadata.');
  }
  if (news.querySelector(selectors.moreLinkPrimarySelector) == null &&
      news.querySelector(selectors.moreLinkSelector) == null) {
    throw StateError('Missing More link.');
  }

  final Document highlights = await fetch('highlights');
  if (!highlights.querySelectorAll(selectors.listCommentSelector).any(
        (Element row) =>
            int.tryParse(row.id) != null &&
            has(row, selectors.listCommentTextSelector) &&
            has(row, selectors.listCommentAuthorSelector) &&
            has(row, selectors.listCommentAgeSelector) &&
            has(row, selectors.listCommentParentSelector),
      )) {
    throw StateError('Missing highlight text or metadata.');
  }
  print('Live story and comment lists matched.');
}

void _verifyLineBreaks() {
  // The API leaves paragraphs open. The thread reader gets the HTML
  // serialized by the DOM, including closing tags.
  const String source = '''
I think
it depends on your usage.<p>For quick tasks I tend to use ruby quickly - write the code,
solve the problem, move on.<p><pre><code>first
  second</code></pre>''';
  const String expected = 'I think it depends on your usage.\n\n'
      'For quick tasks I tend to use ruby quickly - write the code, '
      'solve the problem, move on.\n\n'
      '<pre><code>first\n  second</code></pre>';
  final Map<String, String> formats = <String, String>{
    'API': source,
    'website': parseFragment(source).outerHtml,
  };
  for (final MapEntry<String, String> format in formats.entries) {
    final String actual = HtmlUtils.parseHtml(format.value);
    if (actual != expected) {
      throw StateError(
        'Line break regression in ${format.key} format for HN 51046169.'
        '\nExpected:\n$expected\nActual:\n$actual',
      );
    }
  }
  print('Line breaks matched for both API and website formats.');
}

Future<void> createGithubIssue({
  required String token,
  required String expectedText,
  required String resultText,
}) async {
  final Uri url = Uri.parse(
    'https://api.github.com/repos/livinglist/hacki/issues',
  );
  const String issueTitle = 'Parser check failed.';

  /// Check if an issue with same title already exists.
  final Response<String> response = await dio.getUri<String>(url);
  if (response.data?.contains(issueTitle) ?? false) {
    print('Issue already exists.');
    return;
  } else {
    /// Create the issue if one does not exist.
    final Map<String, String> githubHeaders = <String, String>{
      'Authorization': 'Bearer $token',
      'X-GitHub-Api-Version': '2022-11-28',
      'Content-Type': 'application/json',
    };
    final Map<String, dynamic> githubIssuePayload = <String, dynamic>{
      'assignees': <String>['livinglist'],
      'title': issueTitle,
      'body': '''
| Expected  | Actual |
| ------------- | ------------- |
| ${expectedText.replaceAll('\n', '<br>')} | ${resultText.replaceAll('\n', '<br>')} |''',
    };
    await dio.postUri<String>(
      url,
      data: githubIssuePayload,
      options: Options(headers: githubHeaders),
    );

    print('Issue created.');
  }
}
