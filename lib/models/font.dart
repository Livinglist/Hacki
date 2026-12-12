import 'package:flutter/widgets.dart';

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
  notoSansCJK('Noto Sans CJK', isCjk: true, preview: '中文・日本語・한국어'),
  notoSerifCJK(
    'Noto Serif CJK',
    isCjk: true,
    preview: '中文・日本語・한국어',
    isSerif: true,
  );

  const Font(
    this.uiLabel, {
    this.isSerif = false,
    this.isCjk = false,
    this.preview,
  });

  final String uiLabel;
  final bool isSerif;
  final bool isCjk;
  final String? preview;

  String get family => uiLabel.replaceAll(' ', '');

  /// Existing choices plus alternatives for the resolved app language.
  ///
  /// Retains [selected] across language changes so a saved choice can still
  /// be seen and changed in the picker.
  static List<Font> optionsForLocale(Locale locale, {Font? selected}) {
    final bool showCjk = const <String>{
      'zh',
      'ja',
      'ko',
    }.contains(locale.languageCode);
    final List<Font> alternatives = values
        .where((Font font) => font.isCjk && showCjk)
        .toList();
    return <Font>[
      ...alternatives,
      ...values.where(
        (Font font) =>
            !alternatives.contains(font) && (!font.isCjk || font == selected),
      ),
    ];
  }
}
