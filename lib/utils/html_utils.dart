import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as parser;
import 'package:html_unescape/html_unescape.dart';

abstract final class HtmlUtils {
  static String? getTitle(dynamic input) =>
      parser.parse(input).head?.querySelector('title')?.text;

  static dom.Element? getBody(dynamic input) => parser.parse(input).body;

  static bool hasMatch(dom.Element? element, {required String selector}) =>
      element?.querySelector(selector) != null;

  static Iterable<String>? getIds(
    dom.Element? element, {
    required String selector,
  }) => element
      ?.querySelectorAll(selector)
      .map((dom.Element element) => element.id);

  static Map<String, String>? getHiddenFormValues(dynamic input) {
    final Iterable<dom.Element>? hiddenInputs = getBody(input)
        ?.getElementsByTagName('form')
        .first
        .querySelectorAll("input[type='hidden']");
    return <String, String>{
      if (hiddenInputs != null)
        for (final dom.Element hiddenInput in hiddenInputs)
          hiddenInput.attributes['name']!: hiddenInput.attributes['value']!,
    };
  }

  static final RegExp _codeBlock = RegExp(
    '<pre><code>.*?</code></pre>',
    dotAll: true,
  );
  static final RegExp _lineWrap = RegExp(r'[ \t]*[\r\n][ \t\r\n]*');

  /// Converts Hacker News API text and website HTML to the same display text.
  ///
  /// Source line wraps are spaces in prose. Code keeps its indentation,
  /// line breaks and tags for the code linkifier.
  static String parseHtml(String text) {
    final String parsed = text.splitMapJoin(
      _codeBlock,
      onNonMatch: _parseProse,
    );
    // Decode after handling markup so escaped examples stay literal.
    return HtmlUnescape().convert(parsed).trim();
  }

  static String _parseProse(String text) {
    return text
        .replaceAll(RegExp('<div class="reply">.*?</div>', dotAll: true), '')
        .replaceAllMapped(
          RegExp('<span class="[^"]*">(.*?)</span>', dotAll: true),
          (Match match) => match[1]!,
        )
        .replaceAll(_lineWrap, ' ')
        // The API omits closing paragraph tags. The website DOM adds them.
        .replaceAll('</p>', '')
        .replaceAll(RegExp(r'[ \t]*<p>[ \t]*'), '\n\n')
        .replaceAllMapped(
          RegExp('<i>(.*?)</i>'),
          (Match match) => '*${match[1]}*',
        )
        .replaceAllMapped(RegExp(r'<a href="([^"]*)"[^>]*>.*?</a>(\w)?'), (
          Match match,
        ) {
          final String url = match[1]!;
          final String? gluedChar = match[2];
          return gluedChar == null ? url : '$url $gluedChar';
        });
  }
}
