import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/settings/widgets/tab_bar_settings.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../mocks/mocks.dart';

void main() {
  late PreferenceCubit preferences;
  late TabCubit tabs;

  setUp(() {
    HapticFeedbackUtils.enabled = false;
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    await tabs.close();
    await preferences.close();
    await locator.reset();
    HapticFeedbackUtils.enabled = true;
  });

  Finder tab(StoryType type) => find.byKey(ValueKey<StoryType>(type));

  Future<void> pumpSettings(WidgetTester tester) async {
    preferences = PreferenceCubit(preferenceRepository: PreferenceRepository());
    await preferences.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
    tabs = TabCubit(preferenceCubit: preferences);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: BlocProvider<TabCubit>.value(
                value: tabs,
                child: const TabBarSettings(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> dragTab(
    WidgetTester tester,
    StoryType from,
    StoryType to,
  ) async {
    final Offset start = tester.getCenter(tab(from));
    final Offset distance = tester.getCenter(tab(to)) - start;
    final TestGesture gesture = await tester.startGesture(start);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    for (int i = 0; i < 8; i++) {
      await gesture.moveBy(distance / 8);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('replaces the drop target and keeps the active row reorderable', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    final Offset slot = tester.getCenter(tab(StoryType.best));
    expect(tester.getCenter(tab(StoryType.pool)).dy, greaterThan(slot.dy));

    await dragTab(tester, StoryType.pool, StoryType.best);
    expect(tabs.state.tabs, <StoryType>[
      StoryType.top,
      StoryType.pool,
      StoryType.latest,
      StoryType.ask,
      StoryType.show,
    ]);

    expect(tester.getCenter(tab(StoryType.pool)), slot);
    expect(tester.getCenter(tab(StoryType.best)).dy, greaterThan(slot.dy));

    await dragTab(tester, StoryType.pool, StoryType.ask);
    expect(preferences.state.tabs, <StoryType>[
      StoryType.top,
      StoryType.latest,
      StoryType.ask,
      StoryType.pool,
      StoryType.show,
    ]);
    expect(tabs.state.availableTabs, isNot(contains(StoryType.pool)));
    expect(tabs.state.availableTabs, contains(StoryType.best));
  });

  testWidgets('wraps available tabs and accepts a drop from a later line', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    final Rect editor = tester.getRect(find.byType(TabBarSettings));
    for (final StoryType type in tabs.state.availableTabs) {
      final Rect bounds = tester.getRect(tab(type));
      expect(bounds.left, greaterThanOrEqualTo(editor.left));
      expect(bounds.right, lessThanOrEqualTo(editor.right));
    }
    expect(
      tester.getCenter(tab(StoryType.bestComments)).dy,
      greaterThan(tester.getCenter(tab(StoryType.pool)).dy),
    );
    final Offset slot = tester.getCenter(tab(StoryType.show));
    await dragTab(tester, StoryType.bestComments, StoryType.show);
    expect(tester.getCenter(tab(StoryType.bestComments)), slot);
    expect(tabs.state.tabs, hasLength(5));
    expect(tabs.state.tabs.last, StoryType.bestComments);
    expect(tabs.state.availableTabs, contains(StoryType.show));
    expect(tester.takeException(), isNull);
  });
}
