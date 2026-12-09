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
    small => 'Small'.i18n,
    regular => 'Regular'.i18n,
    large => 'Large'.i18n,
    xlarge => 'XLarge'.i18n,
    xxlarge => 'XXLarge'.i18n,
  };
  final double fontSize;
}
