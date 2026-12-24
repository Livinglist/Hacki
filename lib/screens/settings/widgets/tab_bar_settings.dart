import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

/// A preview of the active home tabs above a scrollable row of alternatives.
///
/// Drags within the preview reorder the tabs. Drags from the lower row
/// replace whichever tab is highlighted when the user releases it.
class TabBarSettings extends StatelessWidget {
  const TabBarSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Dimens.pt16),
      child: BlocBuilder<TabCubit, TabState>(
        builder: (BuildContext context, TabState state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Default tab bar'.i18n),
              _ActiveTabs(tabs: state.tabs),
              Text(
                'Hold and drag a tab below to replace one above.'.i18n,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final StoryType tab in state.availableTabs)
                      _AvailableTab(key: ValueKey<StoryType>(tab), tab: tab),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ActiveTabs extends StatelessWidget {
  const _ActiveTabs({required this.tabs});

  final List<StoryType> tabs;

  @override
  Widget build(BuildContext context) {
    final TabCubit cubit = context.read<TabCubit>();
    return SizedBox(
      height: Dimens.pt64,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return ReorderableListView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemExtent: constraints.maxWidth / tabs.length,
            buildDefaultDragHandles: false,
            onReorderItem: cubit.update,
            onReorderStart: (_) => HapticFeedbackUtils.light(),
            children: <Widget>[
              for (final (int index, StoryType tab) in tabs.indexed)
                ReorderableDelayedDragStartListener(
                  key: ValueKey<StoryType>(tab),
                  index: index,
                  // Each slot accepts a drop across its full width, including
                  // the space around a short label such as ASK.
                  child: DragTarget<StoryType>(
                    onAcceptWithDetails:
                        (DragTargetDetails<StoryType> details) =>
                            cubit.replace(index, details.data),
                    builder:
                        (
                          BuildContext context,
                          List<StoryType?> candidates,
                          List<dynamic> rejected,
                        ) => ColoredBox(
                          color: candidates.isEmpty
                              ? Palette.transparent
                              : Theme.of(context).colorScheme.primaryContainer,
                          child: _TabHandle(tab: tab, isActive: true),
                        ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AvailableTab extends StatelessWidget {
  const _AvailableTab({required this.tab, super.key});

  final StoryType tab;

  @override
  Widget build(BuildContext context) {
    final Widget handle = _TabHandle(tab: tab);
    // A horizontal swipe must still scroll through the available lists.
    return LongPressDraggable<StoryType>(
      data: tab,
      hitTestBehavior: HitTestBehavior.opaque,
      hapticFeedbackOnStart: false,
      onDragStarted: HapticFeedbackUtils.light,
      feedback: FractionalTranslation(
        translation: const Offset(0, -1),
        child: Material(
          elevation: Dimens.pt4,
          color: Theme.of(context).colorScheme.primaryContainer,
          child: handle,
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: handle),
      child: handle,
    );
  }
}

class _TabHandle extends StatelessWidget {
  const _TabHandle({required this.tab, this.isActive = false});

  final StoryType tab;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isActive ? Dimens.pt2 : Dimens.pt12,
      ),
      child: SizedBox(
        height: Dimens.pt64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              height: Dimens.pt36,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isActive ? tab.label.replaceFirst(' ', '\n') : tab.label,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const Icon(
              Icons.drag_handle_outlined,
              color: Palette.grey,
              size: TextDimens.pt14,
            ),
          ],
        ),
      ),
    );
  }
}
