import 'package:hacki/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;

enum ExportDestination {
  qrCode(icon: Icons.qr_code),
  clipBoard(icon: Icons.copy);

  const ExportDestination({required this.icon});

  String get label => switch (this) {
    qrCode => 'modelExportDestinationQrCode'.i18n,
    clipBoard => 'modelExportDestinationClipBoard'.i18n,
  };
  final IconData icon;
}
