import 'package:hacki/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;

enum ExportDestination {
  qrCode(icon: Icons.qr_code),
  clipBoard(icon: Icons.copy);

  const ExportDestination({required this.icon});

  String get label => switch (this) {
    qrCode => L10n.current.modelExportDestinationQrCode,
    clipBoard => L10n.current.modelExportDestinationClipBoard,
  };
  final IconData icon;
}
