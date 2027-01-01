import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/app_environment.dart';
import 'package:hacki/screens/widgets/build_branch_watermark.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const Key contentKey = Key('content');
  const Key tapTargetKey = Key('tap-target');
  const String prSha = 'a1b2c3d456789012345678901234567890123456';
  int taps = 0;

  Future<void> pumpWatermark(
    WidgetTester tester, {
    required String branchName,
    String commitSha = '',
    Size size = const Size(390, 844),
    TextDirection direction = TextDirection.ltr,
    bool useSafeArea = false,
    Brightness brightness = Brightness.light,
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
        theme: ThemeData(brightness: brightness),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: direction,
          child: BuildBranchWatermark(
            branchName: branchName,
            commitSha: commitSha,
            child: child!,
          ),
        ),
        home: Scaffold(
          body: GestureDetector(
            key: tapTargetKey,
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
    await pumpWatermark(tester, branchName: 'master', commitSha: prSha);
    expect(find.text('master'), findsNothing);
    expect(find.text('(a1b2c3d)'), findsNothing);
    expect(find.byKey(contentKey), findsOneWidget);
    await tester.tapAt(const Offset(30, 60));
    expect(taps, 1);
  });

  for (final TextDirection direction in TextDirection.values) {
    testWidgets('short hash follows the branch in $direction', (
      WidgetTester tester,
    ) async {
      await pumpWatermark(
        tester,
        branchName: 'feat/pr-build',
        commitSha: prSha,
        direction: direction,
      );
      final Finder label = find.text('feat/pr-build');
      final Rect bounds = tester.getRect(label);
      final Rect hash = tester.getRect(find.text('(a1b2c3d)'));
      expect(bounds.left, inInclusiveRange(12, 30));
      expect(bounds.top, inInclusiveRange(44, 60));
      expect(hash.left, greaterThan(bounds.right));
      expect(hash.top, bounds.top);
      expect(hash.right, lessThan(390));
      await tester.tapAt(bounds.center);
      await tester.tapAt(hash.center);
      expect(taps, 2, reason: 'The watermark must not intercept app gestures.');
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

  testWidgets('long names leave the short hash visible on small screens', (
    WidgetTester tester,
  ) async {
    final String branchName = List<String>.filled(30, 'feature/').join();
    await pumpWatermark(
      tester,
      branchName: branchName,
      commitSha: prSha,
      size: const Size(240, 480),
    );
    final Rect hash = tester.getRect(find.text('(a1b2c3d)'));
    expect(tester.getRect(find.text(branchName)).right, lessThan(hash.left));
    expect(hash.right, lessThanOrEqualTo(240));
    expect(tester.getSize(find.byKey(contentKey)), const Size(240, 480));
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing metadata remains visibly marked', (
    WidgetTester tester,
  ) async {
    await pumpWatermark(tester, branchName: '');
    expect(find.text('unknown'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget);
  });

  testWidgets('watermark preserves app bounds and safe-area insets', (
    WidgetTester tester,
  ) async {
    await pumpWatermark(tester, branchName: 'master', useSafeArea: true);
    final Rect originalBounds = tester.getRect(find.byKey(contentKey));
    final EdgeInsets originalPadding = MediaQuery.paddingOf(
      tester.element(find.byKey(tapTargetKey)),
    );
    await pumpWatermark(tester, branchName: 'feature/test', useSafeArea: true);
    expect(tester.getRect(find.byKey(contentKey)), originalBounds);
    expect(
      MediaQuery.paddingOf(tester.element(find.byKey(tapTargetKey))),
      originalPadding,
    );
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('watermark has no background and 50% opacity in $brightness', (
      WidgetTester tester,
    ) async {
      await pumpWatermark(
        tester,
        branchName: 'feature/test',
        brightness: brightness,
      );
      final Finder label = find.text('feature/test');
      final Text text = tester.widget<Text>(label);
      final Color onSurface = Theme.of(
        tester.element(label),
      ).colorScheme.onSurface;
      expect(text.style!.color, onSurface.withValues(alpha: 0.5));
      expect(text.style!.backgroundColor, isNull);
      expect(text.style!.background, isNull);
      expect(
        find.ancestor(of: label, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
    });
  }

  testWidgets('default watermark uses compile-time build metadata', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BuildBranchWatermark(child: SizedBox.expand())),
    );
    if (AppEnvironment.buildBranch == 'master') {
      expect(find.byType(Text), findsNothing);
    } else {
      expect(
        find.text(
          AppEnvironment.buildBranch.isEmpty
              ? 'unknown'
              : AppEnvironment.buildBranch,
        ),
        findsOneWidget,
      );
      const String sha = String.fromEnvironment('HACKI_BUILD_SHA');
      if (sha.isEmpty) {
        expect(find.byType(Text), findsOneWidget);
      } else {
        final String prefix = sha.split('').take(7).join();
        expect(find.text('($prefix)'), findsOneWidget);
      }
    }
  });
}
