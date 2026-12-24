import 'package:flutter/foundation.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

/// The home bar and pages with a shared controller for the current selection.
///
/// [pages] contains a page for each of [tabs] in order. [profile] comes last.
class HomeTabs extends StatefulWidget {
  const HomeTabs({
    required this.tabs,
    required this.pages,
    required this.profile,
    required this.isHackerNewsThemeEnabled,
    required this.isSwipeGestureEnabled,
    super.key,
  });

  final List<StoryType> tabs;
  final List<Widget> pages;
  final Widget profile;
  final bool isHackerNewsThemeEnabled;
  final bool isSwipeGestureEnabled;

  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> with TickerProviderStateMixin {
  // TabBarView keys its panels by index. Moving Profile to a new panel must
  // preserve its Settings page and scroll position behind the editor.
  final GlobalKey<State<StatefulWidget>> _profileKey =
      GlobalKey<State<StatefulWidget>>();
  late TabController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TabController(length: widget.tabs.length + 1, vsync: this);
  }

  @override
  void didUpdateWidget(HomeTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(widget.tabs, oldWidget.tabs)) return;

    // Keep Profile selected when the number of feeds changes. Follow a moved
    // feed by type or use its nearest remaining slot if it was removed.
    final int index = _controller.index;
    final int nextIndex = index == oldWidget.tabs.length
        ? widget.tabs.length
        : widget.tabs.indexOf(oldWidget.tabs[index]);

    _controller.dispose();
    _controller = TabController(
      length: widget.tabs.length + 1,
      initialIndex: nextIndex < 0
          ? index.clamp(0, widget.tabs.length - 1)
          : nextIndex,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: PreferredSize(
        preferredSize: const Size(Dimens.zero, Dimens.pt40),
        child: OptionalWrapper(
          enabled: widget.isHackerNewsThemeEnabled,
          wrapper: (Widget child) =>
              ColoredBox(color: HackerNewsTheme.hnOrange, child: child),
          child: Align(
            alignment: Alignment.bottomCenter,
            // Recenter the selected label when a split pane gets narrower.
            // The pages keep their controller and scroll positions.
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) =>
                  CustomTabBar(
                    key: ValueKey<double>(constraints.maxWidth),
                    tabController: _controller,
                    tabs: widget.tabs,
                  ),
            ),
          ),
        ),
      ),
      body: TabBarView(
        physics: widget.isSwipeGestureEnabled
            ? const PageScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        controller: _controller,
        children: <Widget>[
          ...widget.pages,
          KeyedSubtree(key: _profileKey, child: widget.profile),
        ],
      ),
    );
  }
}
