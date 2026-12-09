import 'package:hacki/l10n/l10n.dart';

enum ImportSource {
  qrCode,
  file;

  String get uiLabel => switch (this) {
    qrCode => 'QR Code'.i18n,
    file => 'From File'.i18n,
  };
}
