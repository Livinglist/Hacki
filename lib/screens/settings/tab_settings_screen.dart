import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

/// Edits the home bar by dragging feeds across a fixed section divider.
///
/// Both sections share a scroll view so a drag from the end of the available
/// list can scroll all the way back to the first home tab.
class TabSettingsScreen extends StatelessWidget {
  const TabSettingsScreen({super.key});

  Future<void> _confirmReset(BuildContext context) async {
    HapticFeedbackUtils.selection();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Restore default tabs?'.i18n),
        content: Text(
          StoryType.defaultTabs.map((StoryType tab) => tab.label).join(' · '),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel'.i18n),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Reset tabs'.i18n),
          ),
        ],
      ),
    );
    if (context.mounted && (confirmed ?? false)) {
      context.read<TabCubit>().reset();
      HapticFeedbackUtils.success();
    }
  }

  @override
  Widget build(BuildContext context) {
    final TabCubit cubit = context.read<TabCubit>();
    final ThemeData theme = Theme.of(context);
    final TextStyle? heading = theme.textTheme.titleSmall?.copyWith(
      color: theme.colorScheme.primary,
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.canvasColor,
        title: Text('Tab Settings'.i18n),
        actions: <Widget>[
          IconButton(
            tooltip: 'Reset tabs'.i18n,
            icon: const Icon(Icons.restore),
            onPressed: () => _confirmReset(context),
          ),
        ],
      ),
      body: SafeArea(
        child: BlocBuilder<TabCubit, TabState>(
          builder: (BuildContext context, TabState state) {
            final List<StoryType?> rows = state.rows;
            return ReorderableListView.builder(
              buildDefaultDragHandles: false,
              onReorderStart: (_) => HapticFeedbackUtils.light(),
              onReorderItem: cubit.reorder,
              header: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Dimens.pt16,
                  Dimens.pt12,
                  Dimens.pt16,
                  Dimens.pt4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Drag tabs across the divider to keep 1 to 5 tabs.'.i18n,
                    ),
                    SizedBoxes.pt16,
                    Semantics(
                      header: true,
                      child: Text('Current tabs'.i18n, style: heading),
                    ),
                  ],
                ),
              ),
              itemCount: rows.length,
              itemBuilder: (BuildContext context, int index) {
                final StoryType? tab = rows[index];
                if (tab == null) {
                  return Semantics(
                    key: const ValueKey<String>('available-tabs'),
                    header: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Divider(),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Dimens.pt16,
                            vertical: Dimens.pt8,
                          ),
                          child: Text('Available tabs'.i18n, style: heading),
                        ),
                      ],
                    ),
                  );
                }
                final bool canMove = index != 0 || state.tabs.length > 1;
                return ListTile(
                  key: ValueKey<StoryType>(tab),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: Dimens.pt16,
                  ),
                  title: Text(tab.label),
                  subtitle: Text(tab.description),
                  trailing: ReorderableDragStartListener(
                    index: index,
                    enabled: canMove,
                    child: Semantics(
                      enabled: canMove,
                      label: index < state.tabs.length
                          ? 'Reorder {action}'.i18nWith(<String, Object>{
                              'action': tab.label,
                            })
                          : 'Move {tab} to current tabs'.i18nWith(
                              <String, Object>{'tab': tab.label},
                            ),
                      child: Container(
                        width: Dimens.pt48,
                        height: Dimens.pt48,
                        alignment: AlignmentDirectional.centerEnd,
                        color: Palette.transparent,
                        child: Icon(
                          Icons.drag_handle,
                          color: canMove ? null : theme.disabledColor,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
