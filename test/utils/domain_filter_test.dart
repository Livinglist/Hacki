import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/utils/domain_filter.dart';

void main() {
  group('DomainFilter.normalize', () {
    test('extracts a lowercase host from domains and HTTP(S) URLs', () {
      const Map<String, String> inputs = <String, String>{
        ' example.COM ': 'example.com',
        'Example.com.': 'example.com',
        'https://EXAMPLE.com:8443/article?source=other.com': 'example.com',
        'http://news.example.com/article': 'news.example.com',
      };
      for (final MapEntry<String, String> input in inputs.entries) {
        expect(DomainFilter.normalize(input.key), input.value);
      }
    });

    test('rejects empty, malformed and non-domain input', () {
      const List<String> inputs = <String>[
        '',
        '   ',
        'not a domain.com',
        'example',
        '.example.com',
        'example..com',
        '-example.com',
        'example-.com',
        '*.example.com',
        'ftp://example.com/file',
        'https://',
        'https://[invalid',
        'https://user@example.com',
        'https://example.com@other.com',
      ];
      for (final String input in inputs) {
        expect(DomainFilter.normalize(input), isNull, reason: input);
      }
    });
  });

  group('DomainFilter.matches', () {
    const Set<String> domains = <String>{'example.com'};

    test(
      'matches the exact host and subdomains regardless of case or port',
      () {
        const List<String> urls = <String>[
          'https://example.com/article',
          'http://www.example.com',
          'https://news.blog.example.com/story',
          'https://EXAMPLE.COM:8443/story',
          'https://example.com./story',
        ];
        for (final String url in urls) {
          expect(DomainFilter.matches(url, domains), isTrue, reason: url);
        }
      },
    );

    test('does not match similar hosts, paths, queries or invalid URLs', () {
      const List<String> urls = <String>[
        'https://notexample.com',
        'https://example.com.other.com',
        'https://other.com/example.com?site=example.com',
        'https://example.com@other.com',
        'ftp://example.com/file',
        'example.com/article',
        '//example.com/article',
        '/example.com',
        'https://[invalid',
        '',
      ];
      for (final String url in urls) {
        expect(DomainFilter.matches(url, domains), isFalse, reason: url);
      }
    });

    test(
      'a subdomain filter leaves its parent and sibling domains visible',
      () {
        const Set<String> subdomains = <String>{'news.example.com'};
        expect(
          DomainFilter.matches('https://news.example.com', subdomains),
          isTrue,
        );
        expect(
          DomainFilter.matches('https://blog.news.example.com', subdomains),
          isTrue,
        );
        expect(
          DomainFilter.matches('https://example.com', subdomains),
          isFalse,
        );
        expect(
          DomainFilter.matches('https://www.example.com', subdomains),
          isFalse,
        );
        expect(
          DomainFilter.matches('https://example.com', <String>{}),
          isFalse,
        );
      },
    );
  });
}
