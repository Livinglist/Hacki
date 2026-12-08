import 'package:hacki/l10n/l10n.dart';

enum ImportSource {
  qrCode,
  file;

  String get uiLabel => switch (this) {
    qrCode => 'settingsQrCode'.i18n,
    file => 'settingsFromFile'.i18n,
  };
}
