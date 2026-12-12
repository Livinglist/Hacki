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

  const List<Locale> cjkLocales = <Locale>[
    Locale('zh'),
    Locale('zh', 'CN'),
    Locale('zh', 'TW'),
    Locale('zh', 'HK'),
    Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
      countryCode: 'CN',
    ),
    Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hans',
      countryCode: 'TW',
    ),
    Locale('ja'),
    Locale('ko'),
  ];
  for (final Locale locale in cjkLocales) {
    test('$locale offers the shared CJK alternatives first', () {
      final List<Font> options = Font.optionsForLocale(locale);
      expect(options.take(2), <Font>[Font.notoSansCJK, Font.notoSerifCJK]);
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
        selected: Font.notoSerifCJK,
      );
      expect(
        options.where((Font font) => font == Font.notoSerifCJK),
        hasLength(1),
      );
      expect(options.toSet(), hasLength(options.length));
    }
  });
}
