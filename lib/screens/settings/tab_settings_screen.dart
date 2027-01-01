import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

/// Edits the order of current and available tabs in a single list.
///
/// Both sections share a scroll view so a drag from the end of the available
/// list can scroll all the way back to the first home tab.
class TabSettingsScreen extends StatefulWidget {
  const TabSettingsScreen({super.key});

  @override
  State<TabSettingsScreen> createState() => _TabSettingsScreenState();
}

class _TabSettingsScreenState extends State<TabSettingsScreen> {
  final GlobalKey _dividerKey = GlobalKey();
  late final ScrollController _scroll = ScrollController()
    ..addListener(_updatePreview);

  double? _pointerY;
  double? _dividerOffset;
  bool _canDisplaceLast = false;
  bool _previewingOverflow = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _startDrag(int index) {
    HapticFeedbackUtils.light();
    final int count = context.read<TabCubit>().state.tabs.length;
    _canDisplaceLast = count == StoryType.defaultTabs.length && index > count;
    _dividerOffset = null;
    _updatePreview();
  }

  void _trackPointer(PointerMoveEvent event) {
    final Size viewport = Size(
      context.size!.width,
      _scroll.position.viewportDimension,
    );
    _pointerY = viewport.contains(event.localPosition)
        ? event.position.dy
        : null;
    _updatePreview();
  }

  // Measure once in scroll coordinates, before the gap moves the divider.
  // A drag from the end of the list may scroll it into view mid-gesture.
  void _updatePreview() {
    if (!_canDisplaceLast) return;
    if (_dividerOffset == null) {
      final RenderBox? divider =
          _dividerKey.currentContext?.findRenderObject() as RenderBox?;
      if (divider == null) return;
      _dividerOffset = divider.localToGlobal(Offset.zero).dy + _scroll.offset;
    }
    final double? y = _pointerY;
    final bool preview = y != null && y + _scroll.offset < _dividerOffset!;
    if (preview != _previewingOverflow) {
      setState(() => _previewingOverflow = preview);
    }
  }

  void _drop(int from, int to) {
    final TabCubit cubit = context.read<TabCubit>();
    final int divider = cubit.state.tabs.length;
    // The animated gap can still be at the divider when the pointer has
    // already returned to Available. Keep that drop in the lower section.
    final bool returned = _canDisplaceLast && !_previewingOverflow;
    _clearPreview();
    if (returned && _pointerY == null) return;
    cubit.reorder(from, returned && to <= divider ? divider + 1 : to);
  }

  void _clearPreview() {
    _canDisplaceLast = false;
    if (_previewingOverflow) {
      setState(() => _previewingOverflow = false);
    }
  }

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
      body: BlocBuilder<TabCubit, TabState>(
        builder: (BuildContext context, TabState state) {
          final List<StoryType?> rows = state.rows;
          // Flutter opens a gap for the dragged row. Preview the fifth tab
          // below the divider without changing either saved list.
          if (_previewingOverflow) {
            final int divider = state.tabs.length;
            rows.insert(divider - 1, rows.removeAt(divider));
          }
          return Listener(
            onPointerMove: _trackPointer,
            onPointerCancel: (_) => _clearPreview(),
            child: ReorderableListView.builder(
              scrollController: _scroll,
              buildDefaultDragHandles: false,
              onReorderStart: _startDrag,
              onReorderEnd: (int index) {
                // Keep the preview through the drop animation. A drop back
                // at the source does not trigger onReorderItem.
                if (index > state.tabs.length) _clearPreview();
              },
              onReorderItem: _drop,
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
              footer: const SizedBox(height: Dimens.pt100),
              itemCount: rows.length,
              itemBuilder: (BuildContext context, int index) {
                final StoryType? tab = rows[index];
                // A stable slot key keeps Flutter's animated gap in place when
                // the last tab and the divider exchange positions.
                return KeyedSubtree(
                  key: ValueKey<int>(index),
                  child: tab == null
                      ? _availableHeading(heading)
                      : _tabTile(tab, index, state, theme),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _availableHeading(TextStyle? heading) {
    return Semantics(
      key: _dividerKey,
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

  Widget _tabTile(StoryType tab, int index, TabState state, ThemeData theme) {
    final bool canMove = index != 0 || state.tabs.length > 1;
    return ListTile(
      key: ValueKey<StoryType>(tab),
      contentPadding: const EdgeInsets.symmetric(horizontal: Dimens.pt16),
      title: Text(tab.label),
      subtitle: Text(tab.description),
      trailing: ReorderableDragStartListener(
        index: index,
        enabled: canMove,
        child: Semantics(
          enabled: canMove,
          label: 'Reorder {action}'.i18nWith(<String, Object>{
            'action': tab.label,
          }),
          hint: index < state.tabs.length
              ? null
              : 'Move {tab} to current tabs'.i18nWith(<String, Object>{
                  'tab': tab.label,
                }),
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
  }
}
