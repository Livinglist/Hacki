import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/home/home_screen.dart';
import 'package:hacki/screens/home/widgets/widgets.dart';
import 'package:hacki/screens/widgets/stories_list_view.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mocks/mocks.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockReminderCubit extends MockCubit<ReminderState>
    implements ReminderCubit {}

class _MockStorage extends Mock implements Storage {}

class _MockPinCubit extends MockCubit<PinState> implements PinCubit {}

class _MockHideCubit extends MockCubit<HideState> implements HideCubit {}

class _MockNotificationCubit extends MockCubit<NotificationState>
    implements NotificationCubit {}

void main() {
  setUp(() {
    locator
      ..registerSingleton<Logger>(MockLogger())
      ..registerSingleton<RouteObserver<ModalRoute<dynamic>>>(
        RouteObserver<ModalRoute<dynamic>>(),
      );
    addTearDown(locator.reset);
    ReceiveSharingIntent.setMockValues(
      initialMedia: const <SharedMediaFile>[],
      mediaStream: const Stream<List<SharedMediaFile>>.empty(),
    );
  });

  void testHome(
    String description,
    Future<void> Function(WidgetTester, BuildContext) check, {
    Map<String, Object> preferences = const <String, Object>{},
    Size size = const Size(390, 844),
  }) {
    testWidgets(description, (WidgetTester tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final _MockStorage storage = _MockStorage();
      when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
      HydratedBloc.storage = storage;
      SharedPreferences.setMockInitialValues(preferences);
      final PreferenceRepository repository = PreferenceRepository();
      final TabOrderPreference initialTabOrder = await repository
          .initializeTabOrderPreference();
      final _MockAuthBloc auth = _MockAuthBloc();
      when(
        () => auth.loginRequired,
      ).thenAnswer((_) => const Stream<String>.empty());
      final _MockStoriesBloc stories = _MockStoriesBloc();
      final _MockReminderCubit reminder = _MockReminderCubit();
      final _MockPinCubit pin = _MockPinCubit();
      final _MockHideCubit hide = _MockHideCubit();
      final _MockNotificationCubit notifications = _MockNotificationCubit();
      when(() => stories.state).thenReturn(const StoriesState.init());
      when(() => reminder.state).thenReturn(const ReminderState.init());
      when(() => pin.state).thenReturn(PinState.init());
      when(() => hide.state).thenReturn(HideState.init());
      when(() => notifications.state).thenReturn(NotificationState.init());

      try {
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<PreferenceCubit>(
                lazy: false,
                create: (_) => PreferenceCubit(
                  preferenceRepository: repository,
                  initialTabOrder: initialTabOrder,
                ),
              ),
              BlocProvider<TabCubit>(
                lazy: false,
                create: (BuildContext context) =>
                    TabCubit(preferenceCubit: context.read<PreferenceCubit>()),
              ),
              BlocProvider<AuthBloc>.value(value: auth),
              BlocProvider<StoriesBloc>.value(value: stories),
              BlocProvider<ReminderCubit>.value(value: reminder),
              BlocProvider<SplitViewCubit>(
                create: (BuildContext context) => SplitViewCubit(
                  preferenceCubit: context.read<PreferenceCubit>(),
                ),
              ),
              BlocProvider<PinCubit>.value(value: pin),
              BlocProvider<HideCubit>.value(value: hide),
              BlocProvider<NotificationCubit>.value(value: notifications),
            ],
            child: MaterialApp(
              home: FeatureDiscovery(child: const HomeScreen()),
            ),
          ),
        );
        await check(tester, tester.element(find.byType(HomeScreen)));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        // Let the delayed start of CountdownReminder expire after disposal.
        await tester.pump(const Duration(seconds: 3));
      }
    });
  }

  // Both the 3.8.2 and 6.0 layouts put Show first and Top last. Keeping Top
  // in the list exposes a controller that follows it to its new position.
  for (final MapEntry<String, Object> order in <String, Object>{
    'tabOrder': 43210,
    'tabNames': 'show,top',
  }.entries) {
    testHome('opens the first feed restored from ${order.key}', (
      WidgetTester tester,
      BuildContext context,
    ) async {
      void checkSelection() {
        final TabBarView feeds = tester.widget<TabBarView>(
          find.byType(TabBarView),
        );
        final StoriesListView visibleFeed = tester.widget<StoriesListView>(
          find.byType(StoriesListView).hitTestable(),
        );
        expect(feeds.controller!.index, 0);
        expect(visibleFeed.storyType, StoryType.show);
      }

      // Check the first frame before another pump can hide a flash of Top
      // or a blank screen. Finishing startup must keep the same feed open.
      checkSelection();
      await tester.pump();
      expect(context.read<PreferenceCubit>().state.status, Status.success);
      checkSelection();
    }, preferences: <String, Object>{order.key: order.value});
  }

  const Size unfolded = Size(951, 669);
  const Size folded = Size(466, 678);
  const Size sideWindow = Size(470, 669);

  testHome('keeps the selected feed while folding and resizing', (
    WidgetTester tester,
    BuildContext context,
  ) async {
    final SplitViewCubit splitView = context.read<SplitViewCubit>();
    expect(find.byType(TabletHomeScreen), findsOneWidget);
    expect(splitView.state.enabled, isTrue);
    await tester.pump();
    tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index = 1;
    await tester.pumpAndSettle();

    for (final MapEntry<Size, bool> layout in <Size, bool>{
      folded: false,
      const Size(678, 466): false,
      unfolded: true,
      sideWindow: false,
      const Size(669, 951): true,
    }.entries) {
      final Size size = layout.key;
      final bool tablet = layout.value;
      tester.view.physicalSize = size;
      await tester.pump();
      expect(
        find.byType(tablet ? TabletHomeScreen : MobileHomeScreen),
        findsOneWidget,
      );
      expect(splitView.state.enabled, tablet);
      expect(
        tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index,
        1,
      );
    }
  }, size: unfolded);

  testHome('keeps both layouts clear of the side status bar', (
    WidgetTester tester,
    BuildContext context,
  ) async {
    addTearDown(tester.view.resetPadding);
    for (final FakeViewPadding padding in const <FakeViewPadding>[
      FakeViewPadding(left: 48),
      FakeViewPadding(right: 48),
    ]) {
      tester.view.padding = padding;
      await tester.pump();
      for (final Size size in <Size>[unfolded, sideWindow]) {
        tester.view.physicalSize = size;
        await tester.pump();
        final Rect layout = tester.getRect(
          find.byType(size == unfolded ? TabletHomeScreen : MobileHomeScreen),
        );
        expect(layout.left, padding.left);
        expect(layout.right, size.width - padding.right);
      }
    }
  }, size: sideWindow);

  testHome(
    'honors Split View preferences across window changes',
    (WidgetTester tester, BuildContext context) async {
      await tester.pump();
      final PreferenceCubit preferences = context.read<PreferenceCubit>();
      final SplitViewCubit splitView = context.read<SplitViewCubit>();
      tester.view.physicalSize = unfolded;
      await tester.pump();
      expect(find.byType(MobileHomeScreen), findsOneWidget);
      expect(splitView.state.enabled, isFalse);
      preferences.update(const SplitViewPreference());
      await tester.pumpAndSettle();
      expect(find.byType(TabletHomeScreen), findsOneWidget);
      expect(splitView.state.enabled, isTrue);
    },
    size: folded,
    preferences: <String, Object>{const SplitViewPreference().key: false},
  );
}
