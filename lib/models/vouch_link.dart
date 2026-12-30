import 'package:html/dom.dart' show Document, Element;

/// An action offered by Hacker News for one item and one signed-in user.
///
/// Only the item ID and current vouch state may be saved. The token belongs
/// to the session that fetched this page.
class VouchLink {
  const VouchLink._(this.id, this.auth, this.how);

  final int id;
  final String auth;

  /// The direction to send, or null for links that use `un=t` instead.
  final String? how;

  bool get unvouch => how != 'up';

  // A link pasted into a comment or story cannot describe the reader's
  // vouch state or supply an action token.
  static bool _inPost(Element link) {
    for (Element? node = link.parent; node != null; node = node.parent) {
      if (node.classes.contains('commtext') ||
          node.classes.contains('toptext') ||
          node.classes.contains('titleline')) {
        return true;
      }
    }
    return false;
  }

  static Iterable<VouchLink> fromPage(Document page) sync* {
    for (final Element link in page.querySelectorAll(
      'a[href^="vouch?"], a[href^="/vouch?"]',
    )) {
      final Uri? uri = Uri.tryParse(link.attributes['href']!);
      if (uri == null || _inPost(link)) continue;
      final Map<String, List<String>> params;
      try {
        params = uri.queryParametersAll;
      } on FormatException {
        // A malformed link must not prevent a thread from loading.
        continue;
      }
      if (params.values.any((List<String> values) => values.length != 1)) {
        continue;
      }
      final String? rawId = params['id']?.single;
      final int? id = int.tryParse(rawId ?? '');
      final String? auth = params['auth']?.single;
      if (id == null || id <= 0 || '$id' != rawId) continue;
      if (auth == null || auth.isEmpty) continue;

      // Directionless links need an explicit label. Conflicting directions
      // must never turn a request into the opposite action.
      final String label = link.text.trim().toLowerCase();
      final String? how = params['how']?.single;
      if (params.containsKey('un')) {
        if (params['un']?.single == 't' && how == null && label == 'unvouch') {
          yield VouchLink._(id, auth, null);
        }
      } else if (label.isEmpty && (how == 'up' || how == 'un')) {
        yield VouchLink._(id, auth, how);
      } else if (label == 'vouch' && (how == null || how == 'up')) {
        yield VouchLink._(id, auth, 'up');
      } else if (label == 'unvouch' && (how == null || how == 'un')) {
        yield VouchLink._(id, auth, 'un');
      }
    }
  }
}
