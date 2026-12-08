import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';

enum FontSize {
  small(TextDimens.pt15),
  regular(TextDimens.pt16),
  large(TextDimens.pt17),
  xlarge(TextDimens.pt18),
  xxlarge(TextDimens.pt19);

  const FontSize(this.fontSize);

  String get description => switch (this) {
    small => 'modelFontSizeSmall'.i18n,
    regular => 'modelFontSizeRegular'.i18n,
    large => 'modelFontSizeLarge'.i18n,
    xlarge => 'modelFontSizeXlarge'.i18n,
    xxlarge => 'modelFontSizeXxlarge'.i18n,
  };
  final double fontSize;
}
