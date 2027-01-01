import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/settings/tab_settings_screen.dart';
import 'package:hacki/screens/settings/widgets/tab_bar_settings.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../mocks/mocks.dart';

void main() {
  late PreferenceCubit preferences;
  late TabCubit tabs;

  setUp(() async {
    HapticFeedbackUtils.enabled = false;
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = PreferenceCubit(preferenceRepository: PreferenceRepository());
    await preferences.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
    tabs = TabCubit(preferenceCubit: preferences);
  });

  tearDown(() async {
    await tabs.close();
    await preferences.close();
    await locator.reset();
    HapticFeedbackUtils.enabled = true;
  });

  Finder tab(StoryType type) => find.byKey(ValueKey<StoryType>(type));

  Finder handle(StoryType type) =>
      find.descendant(of: tab(type), matching: find.byIcon(Icons.drag_handle));

  Future<void> pumpSettings(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<TabCubit>.value(
          value: tabs,
          child: const Scaffold(body: TabBarSettings()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.text('Default tab bar'));
    await tester.pumpAndSettle();
    expect(find.byType(TabSettingsScreen), findsOneWidget);
  }

  Future<TestGesture> hoverTab(
    WidgetTester tester,
    StoryType from,
    StoryType to,
  ) async {
    final Offset start = tester.getCenter(handle(from));
    final Offset distance = tester.getCenter(handle(to)) - start;
    final TestGesture gesture = await tester.startGesture(start);
    for (int i = 0; i < 12; i++) {
      await gesture.moveBy(distance / 12);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    return gesture;
  }

  Future<void> dragTab(
    WidgetTester tester,
    StoryType from,
    StoryType to,
  ) async {
    final TestGesture gesture = await hoverTab(tester, from, to);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tabs.state.rows.whereType<StoryType>(),
      unorderedEquals(StoryType.values),
    );
    expect(tabs.state.tabs, preferences.state.tabs);
    expect(tabs.state.availableTabs, preferences.state.availableTabs);
  }

  testWidgets(
    'the tile shows only active pills and opens a scrollable editor',
    (WidgetTester tester) async {
      await pumpSettings(tester);
      expect(find.byType(ListTile), findsOneWidget);
      expect(find.byType(ReorderableListView), findsNothing);
      expect(tab(StoryType.pool), findsNothing);
      for (final StoryType type in StoryType.defaultTabs) {
        final Container pill = tester.widget<Container>(tab(type));
        expect(
          (pill.decoration! as ShapeDecoration).shape,
          isA<StadiumBorder>(),
        );
        expect(
          tester.getCenter(tab(type)).dy,
          tester.getCenter(tab(StoryType.top)).dy,
        );
      }

      await tester.tap(tab(StoryType.top));
      await tester.pumpAndSettle();
      expect(find.text('Tab Settings'), findsOneWidget);
      expect(find.text('Current tabs'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(ReorderableListView), findsOneWidget);
      for (final StoryType type in StoryType.values) {
        await tester.scrollUntilVisible(tab(type), 100);
        final ListTile tile = tester.widget<ListTile>(tab(type));
        expect((tile.title! as Text).data, type.label);
        expect((tile.subtitle! as Text).data, type.description);
        expect(tile.trailing, isA<ReorderableDragStartListener>());
        expect(handle(type), findsOneWidget);
      }
      expect(tabs.state.tabs, StoryType.defaultTabs);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the tab settings list ignores safe area insets', (
    WidgetTester tester,
  ) async {
    tester.view.padding = const FakeViewPadding(
      left: 12,
      top: 44,
      right: 12,
      bottom: 34,
    );
    addTearDown(tester.view.resetPadding);
    await pumpSettings(tester);
    await openEditor(tester);

    expect(
      tester.getRect(find.byType(ReorderableListView)),
      Rect.fromPoints(
        tester.getBottomLeft(find.byType(AppBar)),
        tester.getBottomRight(find.byType(Scaffold)),
      ),
    );
  });

  testWidgets('long tab names wrap under the left edge of the title', (
    WidgetTester tester,
  ) async {
    const List<StoryType> active = <StoryType>[
      StoryType.bestComments,
      StoryType.noobComments,
      StoryType.highlights,
      StoryType.noobStories,
      StoryType.launches,
    ];
    preferences.update(TabOrderPreference.fromTabs(active));
    await pumpSettings(tester, size: const Size(320, 620));

    final Rect title = tester.getRect(find.text('Default tab bar'));
    final Rect tile = tester.getRect(find.byType(ListTile));
    expect(find.byType(Scrollable), findsNothing);
    double? previousTop;
    for (final StoryType type in active) {
      final Rect pill = tester.getRect(tab(type));
      if (pill.top != previousTop) expect(pill.left, title.left);
      expect(pill.right, lessThanOrEqualTo(title.right));
      expect(pill.bottom, lessThanOrEqualTo(tile.bottom));
      previousTop = pill.top;
    }
    expect(
      tester.getTopLeft(tab(active.last)).dy,
      greaterThan(tester.getTopLeft(tab(active.first)).dy),
    );
    await tester.tap(tab(active.last));
    await tester.pumpAndSettle();
    expect(find.byType(TabSettingsScreen), findsOneWidget);
  });

  testWidgets('reordering available tabs preserves the home bar', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    await openEditor(tester);
    final TabState before = tabs.state;
    await dragTab(tester, StoryType.front, StoryType.pool);
    expect(tabs.state.tabs, before.tabs);
    expect(tabs.state.availableTabs, <StoryType>[
      StoryType.front,
      StoryType.pool,
      ...before.availableTabs.skip(2),
    ]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openEditor(tester);
    expect(
      tester.getCenter(tab(StoryType.front)).dy,
      lessThan(tester.getCenter(tab(StoryType.pool)).dy),
    );
  });

  testWidgets('leaving a full bar restores its fifth tab before drop', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    await openEditor(tester);
    final TabState before = tabs.state;
    final Offset start = tester.getCenter(handle(StoryType.pool));
    final TestGesture gesture = await hoverTab(
      tester,
      StoryType.pool,
      StoryType.best,
    );
    double lastTabY() => tester.getCenter(tab(StoryType.show)).dy;
    double dividerY() => tester.getCenter(find.byType(Divider)).dy;
    expect(lastTabY(), greaterThan(dividerY()));
    expect(tabs.state, before);
    expect(TabState.fromPreferences(preferences.state), before);

    await gesture.moveTo(start);
    await tester.pumpAndSettle();
    expect(lastTabY(), lessThan(dividerY()));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tabs.state, before);
    expect(TabState.fromPreferences(preferences.state), before);
  });

  testWidgets('a drag can return from the preview to sort available tabs', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester, size: const Size(390, 1024));
    await openEditor(tester);
    final Offset target = tester.getCenter(handle(StoryType.pool));
    final TestGesture gesture = await hoverTab(
      tester,
      StoryType.front,
      StoryType.best,
    );
    await gesture.moveTo(target);
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(preferences.state.tabs, StoryType.defaultTabs);
    expect(preferences.state.availableTabs.take(2), <StoryType>[
      StoryType.front,
      StoryType.pool,
    ]);
  });

  testWidgets('canceling a drag into a full bar discards the preview', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    await openEditor(tester);
    final TabState before = tabs.state;
    final TestGesture gesture = await hoverTab(
      tester,
      StoryType.front,
      StoryType.show,
    );
    expect(
      tester.getCenter(tab(StoryType.show)).dy,
      greaterThan(tester.getCenter(find.byType(Divider)).dy),
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(tab(StoryType.show)).dy,
      lessThan(tester.getCenter(find.byType(Divider)).dy),
    );
    expect(tabs.state, before);
    expect(TabState.fromPreferences(preferences.state), before);
  });

  testWidgets('a drag from the end scrolls up across the divider', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester, size: const Size(320, 620));
    await openEditor(tester);
    await tester.scrollUntilVisible(tab(StoryType.launches), 250);
    await tester.pumpAndSettle();
    final Rect viewport = tester.getRect(find.byType(ReorderableListView));
    expect(
      viewport.bottom - tester.getBottomLeft(tab(StoryType.launches)).dy,
      Dimens.pt100,
    );
    final Offset start = tester.getCenter(handle(StoryType.launches));
    final TestGesture gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, -24));
    await tester.pump();
    await gesture.moveTo(Offset(start.dx, viewport.top + 4));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(tab(StoryType.show)).dy,
      greaterThan(tester.getCenter(find.byType(Divider)).dy),
    );
    expect(preferences.state.tabs, StoryType.defaultTabs);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(tabs.state.tabs.first, StoryType.launches);
    expect(tabs.state.tabs, hasLength(5));
    expect(tabs.state.availableTabs.first, StoryType.show);
  });

  testWidgets('a full bar inserts at the target and moves out the last tab', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    await openEditor(tester);
    expect(
      tester.getCenter(tab(StoryType.show)).dy,
      lessThan(tester.getCenter(find.byType(Divider)).dy),
    );
    expect(
      tester.getCenter(tab(StoryType.pool)).dy,
      greaterThan(tester.getCenter(find.text('Available tabs')).dy),
    );
    await dragTab(tester, StoryType.pool, StoryType.best);
    expect(tabs.state.tabs, <StoryType>[
      StoryType.top,
      StoryType.pool,
      StoryType.best,
      StoryType.latest,
      StoryType.ask,
    ]);
    expect(tabs.state.availableTabs.first, StoryType.show);

    await dragTab(tester, StoryType.pool, StoryType.ask);
    expect(preferences.state.tabs, <StoryType>[
      StoryType.top,
      StoryType.best,
      StoryType.latest,
      StoryType.ask,
      StoryType.pool,
    ]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tab(StoryType.show), findsNothing);
    expect(
      tester.getCenter(tab(StoryType.pool)).dx,
      greaterThan(tester.getCenter(tab(StoryType.ask)).dx),
    );
  });

  testWidgets('dragging across the divider removes and adds tabs down to one', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    await openEditor(tester);
    for (final StoryType type
        in StoryType.defaultTabs.skip(1).toList().reversed) {
      await dragTab(tester, type, StoryType.pool);
      expect(tabs.state.tabs, isNot(contains(type)));
    }
    expect(tabs.state.tabs, <StoryType>[StoryType.top]);
    final ListTile last = tester.widget<ListTile>(tab(StoryType.top));
    expect((last.trailing! as ReorderableDragStartListener).enabled, isFalse);
    tabs.reorder(0, 2);
    expect(tabs.state.tabs, <StoryType>[StoryType.top]);

    await dragTab(tester, StoryType.pool, StoryType.top);
    expect(tabs.state.tabs, <StoryType>[StoryType.pool, StoryType.top]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tab(StoryType.show), findsNothing);
    expect(
      tester.getCenter(tab(StoryType.pool)).dx,
      lessThan(tester.getCenter(tab(StoryType.top)).dx),
    );
  });

  testWidgets('only confirming reset restores the original tabs', (
    WidgetTester tester,
  ) async {
    const List<StoryType> custom = <StoryType>[StoryType.pool, StoryType.top];
    preferences.update(TabOrderPreference.fromTabs(custom));
    await pumpSettings(tester);
    await openEditor(tester);

    Future<void> openReset() async {
      await tester.tap(find.byTooltip('Reset tabs'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(AlertDialog, 'Restore default tabs?'),
        findsOneWidget,
      );
      expect(tabs.state.tabs, custom);
      expect(preferences.state.tabs, custom);
    }

    await openReset();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await openReset();
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await openReset();
    await tester.tap(find.widgetWithText(TextButton, 'Reset tabs'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tabs.state.tabs, StoryType.defaultTabs);
    expect(preferences.state.tabs, StoryType.defaultTabs);
    expect(tabs.state.availableTabs.first, StoryType.pool);
  });
}
