import 'package:linkify/linkify.dart';
import 'package:material_ui/material_ui.dart';

final RegExp _quoteRegex = RegExp('^>.*', multiLine: true);

class QuoteLinkifier extends Linkifier {
  const QuoteLinkifier();

  @override
  List<LinkifyElement> parse(
    List<LinkifyElement> elements,
    LinkifyOptions options,
  ) {
    final List<LinkifyElement> list = <LinkifyElement>[];

    for (final LinkifyElement element in elements) {
      if (element is! TextElement) {
        list.add(element);
        continue;
      }

      final String text = element.text;
      final String trimmed = text.trimLeft();
      final int offset = text.length - trimmed.length;
      int start = 0;

      // Match by position so repeated quotes keep their place in the reply.
      for (final RegExpMatch match in _quoteRegex.allMatches(trimmed)) {
        final int quoteStart = offset + match.start;
        if (start < quoteStart) {
          list.add(TextElement(text.substring(start, quoteStart)));
        }
        list.add(QuoteElement(match[0]!));
        start = offset + match.end;
      }

      if (start == 0) {
        list.add(element);
      } else if (start < text.length) {
        list.add(TextElement(text.substring(start)));
      }
    }

    return list;
  }
}

/// Represents an element that starts with '>'.
@immutable
class QuoteElement extends LinkifyElement {
  QuoteElement(super.text);

  @override
  String toString() {
    return "QuoteElement: '$text'";
  }

  @override
  bool operator ==(Object other) => equals(other);

  @override
  bool equals(dynamic other) => other is QuoteElement && super.equals(other);

  @override
  int get hashCode => text.hashCode;
}
