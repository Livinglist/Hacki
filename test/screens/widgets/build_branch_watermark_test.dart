import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/app_environment.dart';
import 'package:hacki/screens/widgets/build_branch_watermark.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const Key contentKey = Key('content');
  int taps = 0;

  Future<void> pumpWatermark(
    WidgetTester tester, {
    required String branchName,
    Size size = const Size(390, 844),
    TextDirection direction = TextDirection.ltr,
    bool useSafeArea = false,
  }) async {
    taps = 0;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = const FakeViewPadding(top: 44, left: 12);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      MaterialApp(
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: direction,
          child: BuildBranchWatermark(branchName: branchName, child: child!),
        ),
        home: Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: useSafeArea
                ? const SafeArea(child: SizedBox.expand(key: contentKey))
                : const SizedBox.expand(key: contentKey),
          ),
        ),
      ),
    );
  }

  testWidgets('master has no watermark', (WidgetTester tester) async {
    await pumpWatermark(tester, branchName: 'master');
    expect(find.text('master'), findsNothing);
    expect(find.byKey(contentKey), findsOneWidget);
    await tester.tapAt(const Offset(30, 60));
    expect(taps, 1);
  });

  for (final TextDirection direction in TextDirection.values) {
    testWidgets('branch name stays at the safe top left in $direction', (
      WidgetTester tester,
    ) async {
      await pumpWatermark(
        tester,
        branchName: 'feat/pr-mobile-build-commands',
        direction: direction,
      );
      final Finder label = find.text('feat/pr-mobile-build-commands');
      final Rect bounds = tester.getRect(label);
      expect(bounds.left, inInclusiveRange(12, 30));
      expect(bounds.top, inInclusiveRange(44, 60));
      expect(bounds.right, lessThan(390));
      await tester.tapAt(bounds.center);
      expect(taps, 1, reason: 'The watermark must not intercept app gestures.');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('branch watermark persists above routes and fullscreen dialogs', (
    WidgetTester tester,
  ) async {
    await pumpWatermark(tester, branchName: 'feature/test');
    final Rect initial = tester.getRect(find.text('feature/test'));
    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    final Future<void> route = navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Second screen')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Second screen'), findsOneWidget);
    expect(tester.getRect(find.text('feature/test')), initial);

    final Future<void> dialog = showDialog<void>(
      context: tester.element(find.text('Second screen')),
      builder: (_) => const Dialog.fullscreen(child: Text('Dialog content')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dialog content'), findsOneWidget);
    expect(tester.getRect(find.text('feature/test')), initial);
    navigator.pop();
    await tester.pumpAndSettle();
    await dialog;
    navigator.pop();
    await tester.pumpAndSettle();
    await route;
    expect(tester.takeException(), isNull);
  });

  testWidgets('long names fit small screens without changing layout', (
    WidgetTester tester,
  ) async {
    final String branchName = List<String>.filled(30, 'feature/').join();
    await pumpWatermark(
      tester,
      branchName: branchName,
      size: const Size(240, 480),
    );
    expect(tester.getRect(find.text(branchName)).right, lessThanOrEqualTo(240));
    expect(tester.getSize(find.byKey(contentKey)), const Size(240, 480));
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing metadata remains visibly marked', (
    WidgetTester tester,
  ) async {
    await pumpWatermark(tester, branchName: '');
    expect(find.text('unknown'), findsOneWidget);
  });

  testWidgets('app controls remain below the watermark', (
    WidgetTester tester,
  ) async {
    await pumpWatermark(tester, branchName: 'feature/test', useSafeArea: true);
    expect(
      tester.getTopLeft(find.byKey(contentKey)).dy,
      greaterThan(tester.getBottomLeft(find.text('feature/test')).dy),
    );
  });

  testWidgets('default watermark uses compile-time branch metadata', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BuildBranchWatermark(child: SizedBox.expand())),
    );
    if (AppEnvironment.buildBranch == 'master') {
      expect(find.text('master'), findsNothing);
    } else {
      expect(
        find.text(
          AppEnvironment.buildBranch.isEmpty
              ? 'unknown'
              : AppEnvironment.buildBranch,
        ),
        findsOneWidget,
      );
    }
  });
}
