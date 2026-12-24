import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/screens/widgets/centered_text.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/link_utils.dart';
import 'package:material_ui/material_ui.dart';

class ChangelogScreen extends StatefulWidget {
  const ChangelogScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const ChangelogScreen()),
      );

  @override
  State<ChangelogScreen> createState() => _ChangelogScreenState();
}

class _ChangelogScreenState extends State<ChangelogScreen> {
  late Future<List<ChangelogEntry>> _entries;
  bool _newestFirst = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _entries = DefaultAssetBundle.of(context).loadStructuredData(
      'assets/changelog.json',
      (String data) async => ChangelogEntry.parse(data),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).canvasColor,
        title: Text('Changelog'.i18n),
        actions: <Widget>[
          IconButton(
            tooltip: _newestFirst ? 'Oldest first'.i18n : 'Newest first'.i18n,
            icon: Icon(
              _newestFirst ? Icons.arrow_upward : Icons.arrow_downward,
            ),
            onPressed: () => setState(() => _newestFirst = !_newestFirst),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<ChangelogEntry>>(
          future: _entries,
          builder: _buildHistory,
        ),
      ),
    );
  }

  Widget _buildHistory(
    BuildContext context,
    AsyncSnapshot<List<ChangelogEntry>> snapshot,
  ) {
    if (snapshot.hasError) return CenteredText(text: Constants.errorMessage);
    final List<ChangelogEntry>? entries = snapshot.data;
    if (entries == null) return const SizedBox.shrink();
    if (entries.isEmpty) return const CenteredText.empty();

    return Scrollbar(
      child: ListView.separated(
        key: ValueKey<bool>(_newestFirst),
        padding: const EdgeInsets.all(Dimens.pt16),
        itemCount: entries.length,
        separatorBuilder: (_, _) => const Divider(height: Dimens.pt40),
        itemBuilder: (_, int index) {
          final int position = _newestFirst
              ? entries.length - index - 1
              : index;
          return _Release(entry: entries[position]);
        },
      ),
    );
  }
}

class _Release extends StatelessWidget {
  const _Release({required this.entry});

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
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: Dimens.pt12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(entry.tag, style: theme.textTheme.titleLarge),
            ),
            Text(
              MaterialLocalizations.of(
                context,
              ).formatShortDate(entry.publishedAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.metadataColor,
              ),
            ),
          ],
        ),
        SizedBoxes.pt12,
        if (entry.notes.isEmpty)
          Text('No release notes were published.'.i18n)
        else
          MarkdownBody(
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
          ),
      ],
    );
  }
}
