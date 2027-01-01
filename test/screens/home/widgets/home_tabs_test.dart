import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/home/widgets/home_tabs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../golden_test_utils.dart';

class _MockNotificationCubit extends MockCubit<NotificationState>
    implements NotificationCubit {}

void main() {
  late _MockNotificationCubit notifications;
  late ValueNotifier<List<StoryType>> tabs;

  setUp(() {
    notifications = _MockNotificationCubit();
    when(() => notifications.state).thenReturn(NotificationState.init());
    tabs = ValueNotifier<List<StoryType>>(StoryType.defaultTabs);
  });

  tearDown(() async {
    await notifications.close();
    tabs.dispose();
  });

  Future<void> pumpTabs(WidgetTester tester) => tester.pumpGolden(
    BlocProvider<NotificationCubit>.value(
      value: notifications,
      child: FeatureDiscovery(
        child: ValueListenableBuilder<List<StoryType>>(
          valueListenable: tabs,
          builder:
              (BuildContext context, List<StoryType> active, Widget? child) {
                return HomeTabs(
                  tabs: active,
                  isHackerNewsThemeEnabled: false,
                  isSwipeGestureEnabled: true,
                  pages: <Widget>[
                    for (final StoryType type in active)
                      Center(child: Text(type.name)),
                  ],
                  profile: StatefulBuilder(
                    builder: (BuildContext context, StateSetter setState) =>
                        const Center(child: Text('Profile')),
                  ),
                );
              },
        ),
      ),
    ),
    preferenceState: PreferenceState.init(),
    size: const Size(320, 600),
  );

  void checkSelection(WidgetTester tester, int index, String page) {
    final TabBar bar = tester.widget<TabBar>(find.byType(TabBar));
    final TabBarView view = tester.widget<TabBarView>(find.byType(TabBarView));
    expect(bar.controller, same(view.controller));
    expect(bar.controller!.length, tabs.value.length + 1);
    expect(bar.controller!.index, index);
    expect(find.text(page).hitTestable(), findsOneWidget);
  }

  testWidgets('keeps Profile selected when feeds are removed and added', (
    WidgetTester tester,
  ) async {
    tabs.value = <StoryType>[StoryType.top];
    await pumpTabs(tester);
    checkSelection(tester, 0, 'top');
    await tester.tap(find.byIcon(Icons.person));
    await tester.pumpAndSettle();
    checkSelection(tester, 1, 'Profile');

    final State<StatefulBuilder> profile = tester.state(
      find.byType(StatefulBuilder),
    );

    // Tab Settings can change the number of pages while home is offstage.
    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator),
    )..push<void>(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    tabs.value = <StoryType>[
      StoryType.bestComments,
      StoryType.noobComments,
      StoryType.noobStories,
      StoryType.highlights,
      StoryType.showNew,
    ];
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    checkSelection(tester, 5, 'Profile');
    expect(tester.state(find.byType(StatefulBuilder)), same(profile));
    await tester.binding.setSurfaceSize(const Size(320, 600));
    await tester.pumpAndSettle();
    checkSelection(tester, 5, 'Profile');
    expect(find.byIcon(Icons.person).hitTestable(), findsOneWidget);

    tabs.value = <StoryType>[StoryType.pool];
    await tester.pumpAndSettle();
    checkSelection(tester, 1, 'Profile');
    expect(tester.state(find.byType(StatefulBuilder)), same(profile));
    await tester.drag(find.byType(TabBarView), const Offset(260, 0));
    await tester.pumpAndSettle();
    checkSelection(tester, 0, 'pool');
  });

  testWidgets('follows a moved feed and falls back to the nearest feed', (
    WidgetTester tester,
  ) async {
    await pumpTabs(tester);
    await tester.tap(find.byKey(const ValueKey<StoryType>(StoryType.best)));
    await tester.pumpAndSettle();
    checkSelection(tester, 1, 'best');

    tabs.value = <StoryType>[
      StoryType.ask,
      StoryType.top,
      StoryType.latest,
      StoryType.show,
      StoryType.best,
    ];
    await tester.pumpAndSettle();
    checkSelection(tester, 4, 'best');
    tabs.value = <StoryType>[StoryType.top, StoryType.best];
    await tester.pumpAndSettle();
    checkSelection(tester, 1, 'best');
    tabs.value = <StoryType>[StoryType.ask];
    await tester.pumpAndSettle();
    checkSelection(tester, 0, 'ask');
  });
}
