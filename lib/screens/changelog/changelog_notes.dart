import 'dart:io';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/utils/link_utils.dart';
import 'package:material_ui/material_ui.dart';

class ChangelogNotes extends StatelessWidget {
  const ChangelogNotes({required this.entry, super.key});

  final ChangelogEntry entry;

  String get _markdown => <String>[
    for (final ChangelogLine line in entry.noteLines(
      includeAndroid: Platform.isAndroid,
      includeIos: Platform.isIOS,
      formatCredit: (String author, String pullRequest) =>
          'by {author} in {pullRequest}'.i18nWith(<String, Object>{
            'author': author,
            'pullRequest': pullRequest,
          }),
    ))
      '${line.prefix}${L10n.current.translate(line.text)}${line.suffix}',
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    if (entry.notes.isEmpty) {
      return Text('No release notes were published.'.i18n);
    }
    final ThemeData theme = Theme.of(context);
    return MarkdownBody(
      data: _markdown,
      softLineBreak: true,
      styleSheet: MarkdownStyleSheet(
        p: theme.textTheme.bodyMedium,
        listBullet: theme.textTheme.bodyMedium,
        h2: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        code: theme.textTheme.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        ),
        a: TextStyle(
          color: theme.colorScheme.primary,
          decoration: TextDecoration.underline,
        ),
      ),
      onTapLink: (_, String? href, _) {
        if (href != null) LinkUtils.launch(href, context);
      },
    );
  }
}
