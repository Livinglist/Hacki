import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/repositories/changelog_repository.dart';
import 'package:hacki/screens/changelog/changelog_notes.dart';
import 'package:hacki/screens/widgets/centered_text.dart';
import 'package:hacki/styles/styles.dart';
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

typedef _History = ({
  List<ChangelogEntry> entries,
  Future<DateTime?>? latestDate,
});

class _ChangelogScreenState extends State<ChangelogScreen> {
  AssetBundle? _bundle;
  late Future<_History> _history;
  bool _newestFirst = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AssetBundle bundle = DefaultAssetBundle.of(context);
    if (_bundle == bundle) return;
    _bundle = bundle;
    _history = _loadHistory(ChangelogRepository(bundle));
  }

  Future<_History> _loadHistory(ChangelogRepository repository) async {
    final List<ChangelogEntry> entries = await repository.load();
    // The app may be built before GitHub publishes the newest release.
    return (
      entries: entries,
      latestDate: entries.isEmpty
          ? null
          : repository.fetchPublishedAt(entries.last.tag),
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
        child: FutureBuilder<_History>(
          future: _history,
          builder: _buildHistory,
        ),
      ),
    );
  }

  Widget _buildHistory(BuildContext context, AsyncSnapshot<_History> snapshot) {
    if (snapshot.hasError) return CenteredText(text: Constants.errorMessage);
    final _History? history = snapshot.data;
    if (history == null) return const SizedBox.shrink();
    final List<ChangelogEntry> entries = history.entries;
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
          final ChangelogEntry entry = entries[position];
          if (position == entries.length - 1) {
            return FutureBuilder<DateTime?>(
              future: history.latestDate,
              builder: (_, AsyncSnapshot<DateTime?> date) =>
                  _Release(entry: entry, publishedAt: date.data),
            );
          }
          return _Release(entry: entry, publishedAt: entry.publishedAt);
        },
      ),
    );
  }
}

class _Release extends StatelessWidget {
  const _Release({required this.entry, required this.publishedAt});

  final ChangelogEntry entry;
  final DateTime? publishedAt;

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
            if (publishedAt case final DateTime date)
              Text(
                MaterialLocalizations.of(context).formatShortDate(date),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.metadataColor,
                ),
              ),
          ],
        ),
        SizedBoxes.pt12,
        ChangelogNotes(entry: entry),
      ],
    );
  }
}
