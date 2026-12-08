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
    small => L10n.current.modelFontSizeSmall,
    regular => L10n.current.modelFontSizeRegular,
    large => L10n.current.modelFontSizeLarge,
    xlarge => L10n.current.modelFontSizeXlarge,
    xxlarge => L10n.current.modelFontSizeXxlarge,
  };
  final double fontSize;
}
