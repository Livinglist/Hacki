import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/screens/widgets/custom_linkify/custom_linkify.dart';
import 'package:hacki/utils/linkifier_utils.dart';

void main() {
  group('QuoteLinkifier', () {
    test('keeps both occurrences of the same quote and their replies', () {
      // Hacker News comment 51043952 responds to the same line twice.
      const String quote =
          '> You might end up giving bad actors a powerful model.';
      expect(
        LinkifierUtils.linkify(
          '$quote\n\nFirst reply.\n\n$quote\n\nSecond reply.',
        ),
        <LinkifyElement>[
          QuoteElement(quote),
          TextElement('\n\nFirst reply.\n\n'),
          QuoteElement(quote),
          TextElement('\n\nSecond reply.'),
        ],
      );
    });

    test('keeps longer quotes, leading whitespace and inline text intact', () {
      expect(
        LinkifierUtils.linkify(
          '  > Same\n> Same but longer\nInline > Same\n> Other',
        ),
        <LinkifyElement>[
          TextElement('  '),
          QuoteElement('> Same'),
          TextElement('\n'),
          QuoteElement('> Same but longer'),
          TextElement('\nInline > Same\n'),
          QuoteElement('> Other'),
        ],
      );
    });

    test('leaves code and links in place around a quote', () {
      final CodeElement code = CodeElement('> Code');
      final UrlElement url = UrlElement('https://example.com');
      expect(
        const QuoteLinkifier().parse(<LinkifyElement>[
          code,
          TextElement('> '),
          url,
        ], LinkifierUtils.linkifyOptions),
        <Object>[same(code), QuoteElement('> '), same(url)],
      );
    });
  });
}
