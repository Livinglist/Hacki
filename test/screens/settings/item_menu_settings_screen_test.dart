import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/item_menu_settings_screen.dart';
import 'package:hacki/screens/settings/widgets/item_menu_preview.dart';
import 'package:hacki/screens/settings/widgets/slide_action_settings.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../mocks/mocks.dart';

void main() {
  late PreferenceCubit cubit;

  setUpAll(() {
    locator.registerSingleton<Logger>(MockLogger());
  });

  tearDownAll(locator.reset);

  setUp(() async {
    HapticFeedbackUtils.enabled = false;
    final MockPreferenceRepository repository = MockPreferenceRepository();
    when(() => repository.getBool(any())).thenAnswer((_) async => null);
    when(() => repository.getInt(any())).thenAnswer((_) async => null);
    when(() => repository.getDouble(any())).thenAnswer((_) async => null);
    when(() => repository.getString(any())).thenAnswer((_) async => null);
    when(
      () => repository.initializeLanguagePreference(
        preferenceKey: any(named: 'preferenceKey'),
      ),
    ).thenAnswer((_) async => '');
    when(
      repository.initializeTabOrderPreference,
    ).thenAnswer((_) async => const TabOrderPreference());
    cubit = PreferenceCubit(preferenceRepository: repository);
    await cubit.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
  });

  tearDown(() async {
    await cubit.close();
    HapticFeedbackUtils.enabled = true;
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    Widget child = const ItemMenuSettingsScreen(),
    Size size = const Size(390, 844),
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme(
          ColorScheme.fromSeed(seedColor: Palette.deepOrange),
          Font.robotoSlab,
          isDarkModeEnabled: false,
          isTrueDarkModeEnabled: false,
        ),
        home: BlocProvider<PreferenceCubit>.value(value: cubit, child: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder actionRow(ItemMenuAction action) =>
      find.byKey(ValueKey<ItemMenuAction>(action));

  Finder actionSwitch(ItemMenuAction action) =>
      find.descendant(of: actionRow(action), matching: find.byType(Switch));

  Future<void> openPreview(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.text('Preview'), 200);
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
  }

  List<String?> previewLabels(WidgetTester tester) => tester
      .widgetList<ListTile>(
        find.descendant(
          of: find.byType(ItemMenuPreview),
          matching: find.byType(ListTile),
        ),
      )
      .map((ListTile tile) => (tile.title! as Text).data)
      .toList();

  testWidgets('swap has a circular, fixed-size tap area', (
    WidgetTester tester,
  ) async {
    await pumpSettings(
      tester,
      child: const Scaffold(body: SlideActionSettings()),
    );

    final Finder swap = find.widgetWithIcon(IconButton, Icons.swap_horiz);
    final IconButton button = tester.widget<IconButton>(swap);
    expect(tester.getSize(swap), const Size(48, 48));
    expect(button.style!.shape!.resolve(<WidgetState>{}), isA<CircleBorder>());

    await tester.tapAt(tester.getCenter(swap) + const Offset(30, 0));
    await tester.pumpAndSettle();
    expect(cubit.state.areSlidePanesSwapped, isFalse);

    await tester.tap(swap);
    await tester.pumpAndSettle();
    expect(cubit.state.areSlidePanesSwapped, isTrue);
  });

  testWidgets('the item actions list ignores safe area insets', (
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

    expect(
      tester.getRect(find.byType(ReorderableListView)),
      Rect.fromPoints(
        tester.getBottomLeft(find.byType(AppBar)),
        tester.getBottomRight(find.byType(Scaffold)),
      ),
    );
  });

  testWidgets('Preview is centered below the list without description text', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    await tester.scrollUntilVisible(find.text('Preview'), 200);

    final Finder button = find.widgetWithText(ElevatedButton, 'Preview');
    expect(tester.getCenter(button).dx, 195);
    expect(
      tester.getTopLeft(button).dy,
      greaterThan(
        tester.getBottomLeft(actionRow(ItemMenuAction.viewInBrowser)).dy,
      ),
    );
    expect(find.textContaining('Drag the handles'), findsNothing);
  });

  testWidgets('preview reflects edits and never performs item actions', (
    WidgetTester tester,
  ) async {
    cubit
      ..updateItemMenuActions(<ItemMenuAction>[
        ItemMenuAction.share,
        ItemMenuAction.reply,
        ...ItemMenuAction.values,
      ])
      ..setItemMenuActionEnabled(ItemMenuAction.viewProfile, enabled: false)
      ..setItemMenuActionEnabled(ItemMenuAction.downvote, enabled: false);
    await pumpSettings(tester);
    await openPreview(tester);

    expect(previewLabels(tester), <String>[
      ...cubit.state.enabledItemMenuActions.map(
        (ItemMenuAction action) => action.description,
      ),
      'Cancel',
    ]);
    expect(find.text('example_user'), findsNothing);

    final PreferenceState before = cubit.state;
    await tester.tap(find.text('Upvote').last);
    await tester.pumpAndSettle();
    expect(cubit.state, before);
    expect(find.byType(ItemMenuPreview), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemMenuPreview), findsNothing);
    expect(find.byType(ItemMenuSettingsScreen), findsOneWidget);

    cubit.setItemMenuActionEnabled(ItemMenuAction.share, enabled: false);
    await tester.pumpAndSettle();
    await openPreview(tester);
    expect(previewLabels(tester), isNot(contains('Share')));
  });

  testWidgets(
    'preview includes sample profile details and supports all hidden',
    (WidgetTester tester) async {
      await pumpSettings(tester);
      await openPreview(tester);

      expect(find.text('example_user'), findsOneWidget);
      expect(find.textContaining('3520 karma, created on'), findsOneWidget);

      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      for (final ItemMenuAction action in ItemMenuAction.values) {
        cubit.setItemMenuActionEnabled(action, enabled: false);
      }
      await tester.pumpAndSettle();
      await openPreview(tester);
      expect(previewLabels(tester), <String>['Cancel']);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ItemMenuPreview), findsNothing);
    },
  );

  testWidgets('more opens customization and retains changes when reopened', (
    WidgetTester tester,
  ) async {
    await pumpSettings(
      tester,
      child: const Scaffold(body: SlideActionSettings()),
    );

    await tester.tap(find.byTooltip('Customize item actions'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemMenuSettingsScreen), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(ItemMenuSettingsScreen))),
      isA<MaterialPageRoute<void>>(),
    );
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(actionSwitch(ItemMenuAction.viewProfile));
    await tester.pumpAndSettle();
    expect(
      cubit.state.enabledItemMenuActions,
      isNot(contains(ItemMenuAction.viewProfile)),
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Customize item actions'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Switch>(actionSwitch(ItemMenuAction.viewProfile)).value,
      isFalse,
    );
  });

  testWidgets('sheet editor stays transparent after scrolling', (
    WidgetTester tester,
  ) async {
    await pumpSettings(
      tester,
      child: const ItemMenuSettingsScreen(isInBottomSheet: true),
      size: const Size(800, 568),
    );

    final Finder appBar = find.byType(AppBar);
    final Finder appBarMaterial = find
        .descendant(of: appBar, matching: find.byType(Material))
        .first;

    void expectTransparentEditor() {
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        Palette.transparent,
      );
      expect(
        tester.widget<AppBar>(appBar).backgroundColor,
        Palette.transparent,
      );
      expect(
        tester.widget<Material>(appBarMaterial).type,
        MaterialType.transparency,
      );
    }

    expectTransparentEditor();
    await tester.drag(find.byType(ReorderableListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    final Finder scrollable = find.descendant(
      of: find.byType(ReorderableListView),
      matching: find.byType(Scrollable),
    );
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );
    expectTransparentEditor();
  });

  for (final Size size in <Size>[
    const Size(800, 1200),
    const Size(1200, 800),
  ]) {
    testWidgets('tablet customization stays in sheets at $size', (
      WidgetTester tester,
    ) async {
      await pumpSettings(
        tester,
        size: size,
        child: Scaffold(
          body: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => BlocProvider<PreferenceCubit>.value(
                  value: cubit,
                  child: SizedBox(
                    height: size.height - Dimens.pt120,
                    child: const SlideActionSettings(),
                  ),
                ),
              ),
              child: const Text('Settings'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Customize item actions'));
      await tester.pumpAndSettle();

      final Finder editor = find.byType(ItemMenuSettingsScreen);
      final ModalRoute<dynamic>? route = ModalRoute.of(tester.element(editor));
      expect(route, isA<ModalBottomSheetRoute<void>>());
      final ModalBottomSheetRoute<void> sheetRoute =
          route! as ModalBottomSheetRoute<void>;
      expect(sheetRoute.isScrollControlled, isTrue);
      expect(sheetRoute.showDragHandle, isTrue);
      expect(find.byType(BottomSheet), findsNWidgets(2));
      expect(tester.getSize(editor).height, size.height - Dimens.pt120);
      expect(tester.getTopLeft(editor).dy, greaterThan(0));

      await tester.tap(actionSwitch(ItemMenuAction.viewProfile));
      await tester.pumpAndSettle();
      expect(
        cubit.state.enabledItemMenuActions,
        isNot(contains(ItemMenuAction.viewProfile)),
      );
      await openPreview(tester);
      expect(find.byType(ItemMenuPreview), findsOneWidget);
      expect(find.text('example_user'), findsNothing);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ItemMenuPreview), findsNothing);
      expect(editor, findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(SlideActionSettings), findsOneWidget);
      await tester.tap(find.byTooltip('Customize item actions'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Switch>(actionSwitch(ItemMenuAction.viewProfile)).value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('long pressing a handle starts dragging without a tooltip', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);

    final Finder row = actionRow(ItemMenuAction.viewProfile);
    final Finder handle = find
        .ancestor(
          of: find.descendant(
            of: row,
            matching: find.byIcon(Icons.drag_handle),
          ),
          matching: find.byType(Container),
        )
        .first;
    final Rect tileRect = tester.getRect(row);
    final Rect leadingRect = tester.getRect(
      find.descendant(
        of: row,
        matching: find.byIcon(ItemMenuAction.viewProfile.icon),
      ),
    );
    final Rect dragIconRect = tester.getRect(
      find.descendant(of: handle, matching: find.byIcon(Icons.drag_handle)),
    );
    expect(
      tileRect.right - dragIconRect.right,
      closeTo(leadingRect.left - tileRect.left, 0.01),
    );
    expect(
      find.descendant(of: handle, matching: find.byType(Tooltip)),
      findsNothing,
    );

    // The blank part of the handle remains a usable touch target.
    final TestGesture gesture = await tester.startGesture(
      tester.getRect(handle).centerLeft + const Offset(6, 0),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    expect(find.text('Reorder View profile'), findsNothing);
    for (int step = 0; step < 7; step++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(cubit.state.itemMenuActions[0], ItemMenuAction.searchOnHackerNews);
    expect(cubit.state.itemMenuActions[1], ItemMenuAction.viewProfile);
    expect(
      tester.getTopLeft(actionRow(ItemMenuAction.searchOnHackerNews)).dy,
      lessThan(tester.getTopLeft(actionRow(ItemMenuAction.viewProfile)).dy),
    );
  });

  Future<void> longPressDrag(WidgetTester tester, Offset start) async {
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    for (int step = 0; step < 7; step++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('long pressing anywhere on a row starts dragging it', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);

    final Finder row = actionRow(ItemMenuAction.viewProfile);
    final Rect tileRect = tester.getRect(row);
    final Map<String, Offset> starts = <String, Offset>{
      'title': tester.getCenter(find.text('View profile')),
      'leading icon': tester.getCenter(
        find.descendant(
          of: row,
          matching: find.byIcon(ItemMenuAction.viewProfile.icon),
        ),
      ),
      'switch': tester.getCenter(actionSwitch(ItemMenuAction.viewProfile)),
      'start corner': tileRect.topLeft + const Offset(2, 2),
      'end corner': tileRect.bottomRight - const Offset(2, 2),
    };

    for (final MapEntry<String, Offset> start in starts.entries) {
      cubit.resetItemMenuActions();
      await tester.pumpAndSettle();
      expect(cubit.state.itemMenuActions[0], ItemMenuAction.viewProfile);

      await longPressDrag(tester, start.value);

      expect(cubit.state.itemMenuActions.take(2), <ItemMenuAction>[
        ItemMenuAction.searchOnHackerNews,
        ItemMenuAction.viewProfile,
      ], reason: 'dragging from the ${start.key}');
      expect(
        cubit.state.enabledItemMenuActions,
        unorderedEquals(ItemMenuAction.values),
        reason: 'dragging from the ${start.key} must not toggle the action',
      );
    }
  });

  testWidgets('swiping a row scrolls the list instead of reordering', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester, size: const Size(390, 400));

    await tester.drag(find.text('View profile'), const Offset(0, -120));
    await tester.pumpAndSettle();

    final Finder scrollable = find.descendant(
      of: find.byType(ReorderableListView),
      matching: find.byType(Scrollable),
    );
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );
    expect(cubit.state.itemMenuActions, ItemMenuAction.values);
  });

  testWidgets('toggling retains position and reset restores all defaults', (
    WidgetTester tester,
  ) async {
    final List<ItemMenuAction> reordered = <ItemMenuAction>[
      ItemMenuAction.reply,
      ...ItemMenuAction.values.where(
        (ItemMenuAction action) => action != ItemMenuAction.reply,
      ),
    ];
    cubit.updateItemMenuActions(reordered);
    await pumpSettings(tester);

    await tester.tap(actionSwitch(ItemMenuAction.reply));
    await tester.pumpAndSettle();
    expect(cubit.state.itemMenuActions, reordered);
    expect(
      tester.widget<Switch>(actionSwitch(ItemMenuAction.reply)).value,
      isFalse,
    );
    await tester.tap(actionSwitch(ItemMenuAction.reply));
    await tester.pumpAndSettle();
    expect(cubit.state.itemMenuActions, reordered);
    expect(cubit.state.enabledItemMenuActions, contains(ItemMenuAction.reply));

    cubit.setItemMenuActionEnabled(ItemMenuAction.reply, enabled: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reset item actions'));
    await tester.pumpAndSettle();
    expect(cubit.state.itemMenuActions, ItemMenuAction.values);
    expect(cubit.state.enabledItemMenuActions, ItemMenuAction.values);
  });

  testWidgets('all actions remain reachable on a small screen', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester, size: const Size(320, 568));

    await tester.scrollUntilVisible(
      actionRow(ItemMenuAction.viewInBrowser),
      200,
    );
    expect(actionSwitch(ItemMenuAction.viewInBrowser), findsOneWidget);
    await openPreview(tester);
    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemMenuPreview), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
