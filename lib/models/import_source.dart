import 'package:hacki/l10n/l10n.dart';

enum ImportSource {
  qrCode,
  file;

  String get uiLabel => switch (this) {
    qrCode => L10n.current.settingsQrCode,
    file => L10n.current.settingsFromFile,
  };
}
