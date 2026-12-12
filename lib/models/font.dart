import 'package:flutter/widgets.dart';
import 'package:hacki/l10n/l10n.dart';

enum Font {
  roboto('Roboto'),
  robotoSlab('Roboto Slab', isSerif: true),
  ubuntu('Ubuntu'),
  ubuntuMono('Ubuntu Mono'),
  notoSerif('Noto Serif', isSerif: true),
  exo2('Exo 2'),
  atkinsonHyperlegible('AtkinsonHyperlegible'),
  courier('Courier', isSerif: true),
  // Font preferences store indices. Keep new families after existing entries.
  notoSansSC('Noto Sans SC', languageCode: 'zh', preview: '中文字体预览'),
  notoSerifSC(
    'Noto Serif SC',
    languageCode: 'zh',
    preview: '中文字体预览',
    isSerif: true,
  ),
  notoSansTC('Noto Sans TC', languageCode: 'zh_TW', preview: '中文字體預覽'),
  notoSerifTC(
    'Noto Serif TC',
    languageCode: 'zh_TW',
    preview: '中文字體預覽',
    isSerif: true,
  ),
  notoSansJP('Noto Sans JP', languageCode: 'ja', preview: '日本語のフォント'),
  notoSerifJP(
    'Noto Serif JP',
    languageCode: 'ja',
    preview: '日本語のフォント',
    isSerif: true,
  ),
  notoSansKR('Noto Sans KR', languageCode: 'ko', preview: '한국어 글꼴 미리보기'),
  notoSerifKR(
    'Noto Serif KR',
    languageCode: 'ko',
    preview: '한국어 글꼴 미리보기',
    isSerif: true,
  );

  const Font(
    this.uiLabel, {
    this.isSerif = false,
    this.languageCode,
    this.preview,
  });

  final String uiLabel;
  final bool isSerif;
  final String? languageCode;
  final String? preview;

  String get family => uiLabel.replaceAll(' ', '');

  /// Existing choices plus alternatives for the resolved app language.
  ///
  /// Retains [selected] across language changes so a saved choice can still
  /// be seen and changed in the picker.
  static List<Font> optionsForLocale(Locale locale, {Font? selected}) {
    final String languageCode = L10n.languageCodeForLocale(locale);
    final List<Font> alternatives = values
        .where((Font font) => font.languageCode == languageCode)
        .toList();
    return <Font>[
      ...alternatives,
      ...values.where(
        (Font font) =>
            !alternatives.contains(font) &&
            (font.languageCode == null || font == selected),
      ),
    ];
  }
}
