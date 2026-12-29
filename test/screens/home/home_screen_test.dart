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
import 'package:hacki/screens/widgets/stories_list_view.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mocks/mocks.dart';

/// Supplies the home screen's login prompt stream without loading an account.
class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockReminderCubit extends MockCubit<ReminderState>
    implements ReminderCubit {}

class _MockSplitViewCubit extends MockCubit<SplitViewState>
    implements SplitViewCubit {}

class _MockPinCubit extends MockCubit<PinState> implements PinCubit {}

class _MockHideCubit extends MockCubit<HideState> implements HideCubit {}

class _MockNotificationCubit extends MockCubit<NotificationState>
    implements NotificationCubit {}

/// Exercises the home tabs with stored preferences and no pending login.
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

  // Both the 3.8.2 and 6.0 layouts put Show first and Top last. Keeping Top
  // in the list exposes a controller that follows it to its new position.
  for (final MapEntry<String, Object> order in <String, Object>{
    'tabOrder': 43210,
    'tabNames': 'show,top',
  }.entries) {
    testWidgets('opens the first feed restored from ${order.key}', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        order.key: order.value,
      });
      final PreferenceRepository repository = PreferenceRepository();
      final TabOrderPreference initialTabOrder = await repository
          .initializeTabOrderPreference();
      final _MockAuthBloc auth = _MockAuthBloc();
      when(
        () => auth.loginRequired,
      ).thenAnswer((_) => const Stream<String>.empty());
      final _MockStoriesBloc stories = _MockStoriesBloc();
      final _MockReminderCubit reminder = _MockReminderCubit();
      final _MockSplitViewCubit splitView = _MockSplitViewCubit();
      final _MockPinCubit pin = _MockPinCubit();
      final _MockHideCubit hide = _MockHideCubit();
      final _MockNotificationCubit notifications = _MockNotificationCubit();
      when(() => stories.state).thenReturn(const StoriesState.init());
      when(() => reminder.state).thenReturn(const ReminderState.init());
      when(() => splitView.state).thenReturn(const SplitViewState.init());
      when(() => pin.state).thenReturn(PinState.init());
      when(() => hide.state).thenReturn(HideState.init());
      when(() => notifications.state).thenReturn(NotificationState.init());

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
              BlocProvider<SplitViewCubit>.value(value: splitView),
              BlocProvider<PinCubit>.value(value: pin),
              BlocProvider<HideCubit>.value(value: hide),
              BlocProvider<NotificationCubit>.value(value: notifications),
            ],
            child: MaterialApp(
              home: FeatureDiscovery(child: const HomeScreen()),
            ),
          ),
        );
        // Check the first frame before another pump can hide a flash of Top
        // or a blank screen. Finishing startup must keep the same feed open.
        checkSelection();
        await tester.pump();
        final BuildContext context = tester.element(find.byType(HomeScreen));
        expect(context.read<PreferenceCubit>().state.status, Status.success);
        checkSelection();
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        // Let the delayed start of CountdownReminder expire after disposal.
        await tester.pump(const Duration(seconds: 3));
      }
    });
  }
}
