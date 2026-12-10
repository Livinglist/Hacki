/// Normalizes domain filters and matches story URL hosts.
abstract final class DomainFilter {
  /// The host in a bare domain or HTTP(S) URL, or `null` for invalid input.
  static String? normalize(String input) {
    final String value = input.trim().toLowerCase();
    if (value.isEmpty || RegExp(r'\s').hasMatch(value)) return null;

    final Uri? uri = Uri.tryParse(
      value.contains('://') ? value : 'https://$value',
    );
    if (uri == null || uri.userInfo.isNotEmpty) return null;

    return _host(uri);
  }

  /// Whether [url] belongs to a filtered host or one of its subdomains.
  static bool matches(String url, Set<String> domains) {
    if (domains.isEmpty) return false;
    final Uri? uri = Uri.tryParse(url);
    final String? host = uri == null ? null : _host(uri);
    if (host == null) return false;

    // The dot boundary keeps unrelated names such as notexample.com visible.
    return domains.any(
      (String domain) => host == domain || host.endsWith('.$domain'),
    );
  }

  static String? _host(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;

    final String host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    final List<String> labels = host.split('.');
    if (host.length > 253 || labels.length < 2) return null;
    final RegExp labelPattern = RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$');
    if (labels.any(
      (String label) => label.length > 63 || !labelPattern.hasMatch(label),
    )) {
      return null;
    }

    return host;
  }
}
