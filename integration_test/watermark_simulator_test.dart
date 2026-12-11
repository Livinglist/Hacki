import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/app_environment.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/home/home_screen.dart';
import 'package:hacki/screens/widgets/build_branch_watermark.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:integration_test/integration_test.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/mocks/mocks.dart';

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockTabCubit extends MockCubit<TabState> implements TabCubit {}

class _MockNotificationCubit extends MockCubit<NotificationState>
    implements NotificationCubit {}

class _MockPinCubit extends MockCubit<PinState> implements PinCubit {}

class _MockReminderCubit extends MockCubit<ReminderState>
    implements ReminderCubit {}

class _MockSplitViewCubit extends MockCubit<SplitViewState>
    implements SplitViewCubit {}

class _MockReviewRequestCubit extends MockCubit<ReviewRequestState>
    implements ReviewRequestCubit {}

class _MockHideCubit extends MockCubit<HideState> implements HideCubit {}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late _MockStoriesBloc stories;
  late _MockAuthBloc auth;
  late _MockPreferenceCubit preferences;
  late _MockTabCubit tabs;
  late _MockNotificationCubit notifications;
  late _MockPinCubit pins;
  late _MockReminderCubit reminders;
  late _MockSplitViewCubit splitView;
  late _MockReviewRequestCubit review;
  late _MockHideCubit hide;
  late List<Story> feed;

  setUpAll(() {
    registerFallbackValue(Story.empty());
  });

  setUp(() async {
    L10n.reset();
    HapticFeedbackUtils.enabled = false;
    locator
      ..registerSingleton<Logger>(MockLogger())
      ..registerSingleton<RouteObserver<ModalRoute<dynamic>>>(
        RouteObserver<ModalRoute<dynamic>>(),
      );
    final MockPreferenceRepository repository = MockPreferenceRepository();
    when(() => repository.hasSeenTour).thenAnswer((_) async => true);
    locator.registerSingleton<PreferenceRepository>(repository);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ReceiveSharingIntent.setMockValues(
      initialMedia: <SharedMediaFile>[],
      mediaStream: const Stream<List<SharedMediaFile>>.empty(),
    );
    feed = _storySnapshot.map(Story.fromJson).toList();
    stories = _MockStoriesBloc();
    auth = _MockAuthBloc();
    preferences = _MockPreferenceCubit();
    tabs = _MockTabCubit();
    notifications = _MockNotificationCubit();
    pins = _MockPinCubit();
    reminders = _MockReminderCubit();
    splitView = _MockSplitViewCubit();
    review = _MockReviewRequestCubit();
    hide = _MockHideCubit();
    when(() => stories.state).thenReturn(
      StoriesState.init(
        storiesByType: <StoryType, List<Story>>{
          for (final StoryType type in StoryType.values) type: feed,
        },
        statusByType: <StoryType, Status>{
          for (final StoryType type in StoryType.values) type: Status.success,
        },
        currentPageByType: <StoryType, int>{
          for (final StoryType type in StoryType.values) type: 1,
        },
      ),
    );
    when(() => stories.hasRead(any())).thenReturn(false);
    when(() => auth.state).thenReturn(const AuthState.init());
    when(() => preferences.state).thenReturn(
      PreferenceState.init()
          .copyWithPreference(const RichStoryTilePreference(val: false))
          .copyWithPreference(const FaviconModePreference(val: false))
          .copyWithPreference(const LanguagePreference(val: 'en')),
    );
    when(() => tabs.state).thenReturn(const TabState(tabs: StoryType.values));
    when(() => notifications.state).thenReturn(NotificationState.init());
    when(() => pins.state).thenReturn(PinState.init());
    when(
      () => reminders.state,
    ).thenReturn(const ReminderState(storyId: null, hasShown: true));
    when(() => splitView.state).thenReturn(const SplitViewState.init());
    when(() => review.state).thenReturn(
      ReviewRequestState(
        launchCounter: 1,
        firstRecordedLaunchDate: DateTime.now(),
        hasShown: true,
      ),
    );
    when(() => hide.state).thenReturn(HideState.init());
  });

  tearDown(() async {
    for (final BlocBase<dynamic> bloc in <BlocBase<dynamic>>[
      stories,
      auth,
      preferences,
      tabs,
      notifications,
      pins,
      reminders,
      splitView,
      review,
      hide,
    ]) {
      await bloc.close();
    }
    HapticFeedbackUtils.enabled = true;
    L10n.reset();
    await locator.reset();
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('capture simulator HomeScreen in ${brightness.name} theme', (
      WidgetTester tester,
    ) async {
      expect(AppEnvironment.buildBranch, 'feat/pr-mobile-build-commands');
      final bool isDarkMode = brightness == Brightness.dark;
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          statusBarBrightness: brightness,
          statusBarIconBrightness: isDarkMode
              ? Brightness.light
              : Brightness.dark,
        ),
      );
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<StoriesBloc>.value(value: stories),
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<PreferenceCubit>.value(value: preferences),
            BlocProvider<TabCubit>.value(value: tabs),
            BlocProvider<NotificationCubit>.value(value: notifications),
            BlocProvider<PinCubit>.value(value: pins),
            BlocProvider<ReminderCubit>.value(value: reminders),
            BlocProvider<SplitViewCubit>.value(value: splitView),
            BlocProvider<ReviewRequestCubit>.value(value: review),
            BlocProvider<HideCubit>.value(value: hide),
          ],
          child: FeatureDiscovery(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: L10n.localeForLanguageCode('en'),
              supportedLocales: L10n.supportedLocales,
              localeListResolutionCallback: L10n.localeListResolutionCallback,
              localizationsDelegates: L10n.localizationsDelegates,
              theme: AppTheme.theme(
                ColorScheme.fromSeed(
                  seedColor: Palette.deepOrange,
                  brightness: brightness,
                ),
                Font.robotoSlab,
                isDarkModeEnabled: isDarkMode,
                isTrueDarkModeEnabled: false,
              ),
              builder: (BuildContext context, Widget? child) =>
                  LocaleListener(child: BuildBranchWatermark(child: child!)),
              home: const HomeScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('feat/pr-mobile-build-commands'), findsOneWidget);
      expect(
        find.textContaining(feed.first.title, findRichText: true),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 300));
      final List<int> screenshot = await binding.takeScreenshot(
        'hacki-home-watermark-${brightness.name}',
      );
      expect(screenshot, isNotEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });
  }
}

// Snapshot of public Hacker News top stories used for reproducible UI captures.
const List<Map<String, Object>> _storySnapshot = <Map<String, Object>>[
  <String, Object>{
    'id': 50843712,
    'title': 'GitLab pushes a prompt injection to every instance',
    'url':
        'https://blog.dera.page/posts/gitlab-pushes-a-prompt-inje'
        'ction-to-every-instance/',
    'time': 1796933586,
    'by': 'gwehrli',
    'score': 387,
    'descendants': 226,
    'type': 'story',
  },
  <String, Object>{
    'id': 50823234,
    'title':
        'Romacs: Emacs in Rust, 180x Faster and Finally '
        'Multi-threaded',
    'url': 'https://thanosapollo.org/posts/romacs-intro/',
    'time': 1796827734,
    'by': 'gjvc',
    'score': 106,
    'descendants': 52,
    'type': 'story',
  },
  <String, Object>{
    'id': 50844197,
    'title': 'Bring back netbooks please',
    'url': 'https://jetgirl.art/bring-back-netbooks-please/',
    'time': 1796935723,
    'by': 'speckx',
    'score': 175,
    'descendants': 196,
    'type': 'story',
  },
  <String, Object>{
    'id': 50841026,
    'title': 'Gemini Transcribe 1',
    'url':
        'https://blog.google/innovation-and-ai/models-and-researc'
        'h/gemini-models/gemini-transcribe-1/',
    'time': 1796923054,
    'by': 'acossta',
    'score': 413,
    'descendants': 234,
    'type': 'story',
  },
  <String, Object>{
    'id': 50843521,
    'title': 'Attention really is all you need',
    'url':
        'https://nickalexander.org/attention-really-is-all-you-ne'
        'ed.html',
    'time': 1796932907,
    'by': 'nick007',
    'score': 324,
    'descendants': 129,
    'type': 'story',
  },
  <String, Object>{
    'id': 50842081,
    'title': 'Evangelion UI',
    'url': 'https://www.ff.bio/ui/evangelion',
    'time': 1796927333,
    'by': 'frownyface',
    'score': 273,
    'descendants': 54,
    'type': 'story',
  },
  <String, Object>{
    'id': 50846306,
    'title': 'Breaking HDCP 2.x – Part 1: Keys in the Firmware',
    'url':
        'https://binary.ninja/2026/12/10/breaking-hdcp-2x-keys-in'
        '-the-firmware.html',
    'time': 1796945555,
    'by': 'piotrgrabowski',
    'score': 48,
    'descendants': 16,
    'type': 'story',
  },
  <String, Object>{
    'id': 50843876,
    'title': 'Visualizing code helps a lot',
    'url':
        'https://www.robimoller.com/blog/article/2026/12/visualiz'
        'ing-code-helps-a-lot',
    'time': 1796934297,
    'by': 'robimoller',
    'score': 141,
    'descendants': 58,
    'type': 'story',
  },
  <String, Object>{
    'id': 50837516,
    'title': 'Qwen-SVG',
    'url': 'https://github.com/QwenLM/Qwen-SVG',
    'time': 1796907021,
    'by': 'theanonymousone',
    'score': 650,
    'descendants': 91,
    'type': 'story',
  },
  <String, Object>{
    'id': 50843120,
    'title': 'Grafana introduces open-weight models for Observability',
    'url':
        'https://grafana.com/press/2026/12/10/grafana-labs-introd'
        'uces-specialized-open-weight-and-decision-models/',
    'time': 1796931457,
    'by': 'shorez',
    'score': 156,
    'descendants': 10,
    'type': 'story',
  },
  <String, Object>{
    'id': 50846892,
    'title': 'Artex: AI autonomous penetration testing system',
    'url': 'https://github.com/BaaRai/ARTEX',
    'time': 1796949096,
    'by': 'lobo_tuerto',
    'score': 11,
    'descendants': 1,
    'type': 'story',
  },
  <String, Object>{
    'id': 50843623,
    'title': 'MyTcl Is a Tcl/Tk IDE',
    'url': 'https://wiki.tcl-lang.org/page/MyTcl+2',
    'time': 1796933195,
    'by': 'blacksqr',
    'score': 86,
    'descendants': 21,
    'type': 'story',
  },
];
