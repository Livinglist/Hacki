import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/screens/changelog/changelog_notes.dart';
import 'package:material_ui/material_ui.dart';

class ReleaseNotesDialog extends StatelessWidget {
  const ReleaseNotesDialog({required this.entry, super.key});

  final ChangelogEntry entry;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        'What’s new in Hacki {version}'.i18nWith(<String, Object>{
          'version': 'v${entry.version}',
        }),
      ),
      content: ChangelogNotes(entry: entry),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('Changelog'.i18n),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Okay'.i18n),
        ),
      ],
    );
  }
}
