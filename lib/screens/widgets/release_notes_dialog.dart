import 'dart:io';

import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class ReleaseNotesDialog extends StatelessWidget {
  const ReleaseNotesDialog({required this.version, super.key});

  final String version;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        'What’s new in Hacki {version}'.i18nWith(<String, Object>{
          'version': version,
        }),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Dimens.pt12,
        // Update these bundled highlights with the version in pubspec.yaml.
        children: <Widget>[
          if (Platform.isIOS)
            Text('Home Screen widgets can now show several stories.'.i18n),
          Text('Hidden stories stay hidden when you refresh the feed.'.i18n),
          Text('You stay signed in when you open Hacki offline.'.i18n),
        ],
      ),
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
