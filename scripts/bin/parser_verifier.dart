import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:dio/dio.dart';
import 'package:html/dom.dart' hide Comment;
import 'package:html/parser.dart';

// Share the app's pure Dart parser without requiring Flutter in this package.
// ignore: avoid_relative_lib_imports
import '../../lib/utils/html_utils.dart';

final Dio dio = Dio();

Future<void> main(List<String> arguments) async {
  final ArgParser parser = ArgParser()
    ..addFlag('fixtures-only', negatable: false)
    ..addOption('github-token', abbr: 't');
  final ArgResults args = parser.parse(arguments);

  _verifyLineBreaks();
  if (args['fixtures-only'] as bool) return;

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
  const String athingComtrSelector =
      '#hnmain > tbody > tr > td > table > tbody > .athing.comtr';
  final List<Element> elements = document.querySelectorAll(athingComtrSelector);

  if (elements.isEmpty) throw StateError('No comment from Hacker News.');
  const String commentTextSelector =
      '''td > table > tbody > tr > td.default > div.comment > div.commtext''';
  final Element? body = elements.first.querySelector(commentTextSelector);
  final String parsedText = HtmlUtils.parseHtml(body?.innerHtml ?? '');

  if (parsedText == text) {
    print('Live comment matched.');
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
