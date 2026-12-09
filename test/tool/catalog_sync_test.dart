import 'package:flutter_test/flutter_test.dart';

import '../../tool/i18n/catalog_sync.dart';

void main() {
  test('keeps existing translations, removes unused keys '
      'and translates only new keys', () async {
    final Map<String, Map<String, String>> before =
        <String, Map<String, String>>{
          'en': <String, String>{'Keep': 'Keep', 'Old': 'Old'},
          'es': <String, String>{'Keep': 'Conservar', 'Old': 'Antiguo'},
        };
    final List<String> requests = <String>[];
    final CatalogPlan plan = await planCatalogSync(
      sources: <String>{'Keep', 'New'},
      catalogs: before,
      translate: (String language, List<String> sources) async {
        requests.add('$language:${sources.join(',')}');
        return <String, String>{'New': 'Nuevo'};
      },
    );
    expect(requests, <String>['es:New']);
    expect(plan.catalogs['en'], <String, String>{'Keep': 'Keep', 'New': 'New'});
    expect(plan.catalogs['es'], <String, String>{
      'Keep': 'Conservar',
      'New': 'Nuevo',
    });
    expect(before['es'], <String, String>{
      'Keep': 'Conservar',
      'Old': 'Antiguo',
    });
  });

  test('unchanged keys never call the translation API', () async {
    final CatalogPlan plan = await planCatalogSync(
      sources: <String>{'Keep'},
      catalogs: <String, Map<String, String>>{
        'en': <String, String>{'Keep': 'Keep'},
        'es': <String, String>{'Keep': 'Conservar'},
      },
      translate: (_, _) => throw StateError('Must not call an API'),
    );
    expect(plan.needsTranslation, isFalse);
    expect(plan.catalogs['es']!['Keep'], 'Conservar');
  });

  test(
    'check mode reports missing translations without adding English fallbacks',
    () async {
      final CatalogPlan plan = await planCatalogSync(
        sources: <String>{'New'},
        catalogs: <String, Map<String, String>>{
          'en': <String, String>{},
          'es': <String, String>{},
        },
      );
      expect(plan.needsTranslation, isTrue);
      expect(plan.missing, <String, List<String>>{
        'es': <String>['New'],
      });
      expect(plan.catalogs['es'], isEmpty);
      expect(plan.catalogs['en']!['New'], 'New');
    },
  );

  test('batches API requests and never translates English', () async {
    final Set<String> sources = <String>{
      for (int i = 0; i < 45; i++) 'Text $i',
    };
    final List<int> batches = <int>[];
    final CatalogPlan plan = await planCatalogSync(
      sources: sources,
      catalogs: <String, Map<String, String>>{
        'en': <String, String>{},
        'de': <String, String>{},
      },
      translate: (String language, List<String> batch) async {
        expect(language, 'de');
        batches.add(batch.length);
        return <String, String>{
          for (final String s in batch) s: 'Übersetzt $s',
        };
      },
    );
    expect(batches, <int>[20, 20, 5]);
    expect(plan.catalogs['de']!.length, 45);
  });

  test('API failure leaves all input catalogs untouched', () async {
    final Map<String, Map<String, String>> before =
        <String, Map<String, String>>{
          'en': <String, String>{'Old': 'Old'},
          'de': <String, String>{'Old': 'Alt'},
          'es': <String, String>{'Old': 'Antiguo'},
        };
    await expectLater(
      planCatalogSync(
        sources: <String>{'New'},
        catalogs: before,
        translate: (String language, List<String> sources) async {
          if (language == 'es') throw StateError('API unavailable');
          return <String, String>{'New': 'Neu'};
        },
      ),
      throwsStateError,
    );
    expect(before['de'], <String, String>{'Old': 'Alt'});
    expect(before['en'], <String, String>{'Old': 'Old'});
  });

  test(
    'rejects incorrect API keys and changed placeholder or plural arguments',
    () async {
      const String source = '{n, plural, one{1 item} other{{n} items}}';
      for (final Map<String, String> response in <Map<String, String>>[
        <String, String>{'wrong': 'text'},
        <String, String>{source: '{name}'},
        <String, String>{source: '{n} items'},
      ]) {
        await expectLater(
          planCatalogSync(
            sources: <String>{source},
            catalogs: <String, Map<String, String>>{
              'en': <String, String>{},
              'es': <String, String>{},
            },
            translate: (_, _) async => response,
          ),
          throwsFormatException,
        );
      }
    },
  );

  test('catalog JSON is deterministic and preserves original whitespace', () {
    expect(
      encodeCatalog(<String, String>{' Text\n': ' Texto\n'}),
      '{\n  " Text\\n": " Texto\\n"\n}\n',
    );
  });
}
