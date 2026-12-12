import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';

void main() {
  test('saved indices still select every original font', () {
    const List<Font> original = <Font>[
      Font.roboto,
      Font.robotoSlab,
      Font.ubuntu,
      Font.ubuntuMono,
      Font.notoSerif,
      Font.exo2,
      Font.atkinsonHyperlegible,
      Font.courier,
    ];
    for (int index = 0; index < original.length; index++) {
      expect(
        PreferenceState.init()
            .copyWithPreference(FontPreference(val: index))
            .font,
        original[index],
      );
    }
  });

  final Map<Locale, List<Font>> alternatives = <Locale, List<Font>>{
    const Locale('zh', 'CN'): <Font>[Font.notoSansSC, Font.notoSerifSC],
    const Locale('zh', 'TW'): <Font>[Font.notoSansTC, Font.notoSerifTC],
    const Locale('zh', 'HK'): <Font>[Font.notoSansTC, Font.notoSerifTC],
    const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
      countryCode: 'CN',
    ): <Font>[
      Font.notoSansTC,
      Font.notoSerifTC,
    ],
    const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hans',
      countryCode: 'TW',
    ): <Font>[
      Font.notoSansSC,
      Font.notoSerifSC,
    ],
    const Locale('ja'): <Font>[Font.notoSansJP, Font.notoSerifJP],
    const Locale('ko'): <Font>[Font.notoSansKR, Font.notoSerifKR],
  };
  for (final MapEntry<Locale, List<Font>> entry in alternatives.entries) {
    test('${entry.key} offers its regional alternatives first', () {
      final List<Font> options = Font.optionsForLocale(entry.key);
      expect(options.take(2), entry.value);
      expect(options.skip(2), Font.values.take(8));
    });
  }

  test('other languages keep the original choices', () {
    expect(Font.optionsForLocale(const Locale('en')), Font.values.take(8));
    expect(Font.optionsForLocale(const Locale('fr')), Font.values.take(8));
  });

  test('language changes retain the selected font exactly once', () {
    for (final Locale locale in <Locale>[
      const Locale('en'),
      const Locale('ja'),
      const Locale('ko'),
    ]) {
      final List<Font> options = Font.optionsForLocale(
        locale,
        selected: Font.notoSerifJP,
      );
      expect(
        options.where((Font font) => font == Font.notoSerifJP),
        hasLength(1),
      );
      expect(options.toSet(), hasLength(options.length));
    }
  });
}
