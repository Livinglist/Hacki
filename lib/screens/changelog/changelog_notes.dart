import 'dart:io';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/link_utils.dart';
import 'package:material_ui/material_ui.dart';

class ChangelogNotes extends StatelessWidget {
  const ChangelogNotes({required this.entry, super.key});

  final ChangelogEntry entry;

  // Keep GitHub's comparison and pull request links readable on narrow screens.
  static final RegExp _comparison = RegExp(
    r'\*\*Full Changelog\*\*: (https://github\.com/Livinglist/Hacki/compare/\S+)',
  );
  static final RegExp _pullRequest = RegExp(
    r'in (https://github\.com/Livinglist/Hacki/pull/(\d+))',
  );

  String get _markdown => entry.notes
      .replaceAllMapped(
        _comparison,
        (Match match) => '[Full Changelog](${match[1]})',
      )
      .replaceAllMapped(
        _pullRequest,
        (Match match) => 'in [#${match[2]}](${match[1]})',
      );

  @override
  Widget build(BuildContext context) {
    if (entry.notes.isEmpty) {
      return Text('No release notes were published.'.i18n);
    }
    if (entry.publishedAt == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Dimens.pt12,
        children: <Widget>[
          for (final String note in entry.highlights(
            includeIos: Platform.isIOS,
          ))
            Text(L10n.current.translate(note)),
        ],
      );
    }

    final ThemeData theme = Theme.of(context);
    return MarkdownBody(
      data: _markdown,
      softLineBreak: true,
      styleSheet: MarkdownStyleSheet(
        p: theme.textTheme.bodyMedium,
        listBullet: theme.textTheme.bodyMedium,
        code: theme.textTheme.bodyMedium?.copyWith(
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        ),
        h2: theme.textTheme.titleSmall,
        a: TextStyle(color: theme.colorScheme.primary),
      ),
      onTapLink: (_, String? href, _) {
        if (href != null) LinkUtils.launch(href, context);
      },
    );
  }
}
