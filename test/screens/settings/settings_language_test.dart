import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/changelog/changelog_screen.dart';
import 'package:hacki/screens/settings/settings_screen.dart';
import 'package:hacki/screens/settings/widgets/language_settings.dart';
import 'package:hacki/screens/settings/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mocks/mocks.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

class _MockTabCubit extends MockCubit<TabState> implements TabCubit {}

class _MockNetworkProxyCubit extends MockCubit<NetworkProxyState>
    implements NetworkProxyCubit {}

void main() {
  late PreferenceCubit preferences;
  late _MockAuthBloc auth;
  late _MockStoriesBloc stories;
  late _MockTabCubit tabs;
  late _MockNetworkProxyCubit proxy;

  setUp(() async {
    L10n.reset();
    HapticFeedbackUtils.enabled = false;
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{
      const LanguagePreference().key: 'en',
      FetchModePreference().key: FetchMode.eager.index,
      CommentsOrderPreference().key: CommentsOrder.oldestFirst.index,
      // Relative labels are stable while this multi-language test crosses a
      // minute boundary; absolute date formatting has fixed-timestamp tests.
      DateFormatPreference().key: DateDisplayFormat.timeAgo.index,
      HackerNewsDataSourcePreference().key: HackerNewsDataSource.web.index,
      StoryMarkingModePreference().key: StoryMarkingMode.tap.index,
      const MarkReadStoriesModePreference().key: true,
      // The story preview does not need network images in this screen test.
      const RichStoryTilePreference().key: false,
      const FaviconModePreference().key: false,
    });
    preferences = PreferenceCubit(preferenceRepository: PreferenceRepository());
    await preferences.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
    auth = _MockAuthBloc();
    stories = _MockStoriesBloc();
    tabs = _MockTabCubit();
    proxy = _MockNetworkProxyCubit();
    when(() => auth.state).thenReturn(const AuthState.init());
    when(() => stories.state).thenReturn(const StoriesState.init());
    when(
      () => tabs.state,
    ).thenReturn(TabState.fromPreferences(preferences.state));
    when(() => proxy.state).thenReturn(
      const NetworkProxyState(
        proxy: NetworkProxy.none(),
        isAppliedToWebViews: true,
      ),
    );
  });

  tearDown(() async {
    await preferences.close();
    await auth.close();
    await stories.close();
    await tabs.close();
    await proxy.close();
    HapticFeedbackUtils.enabled = true;
    L10n.reset();
    await locator.reset();
  });

  Future<GoRouter> pumpSettings(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final GoRouter router = GoRouter(
      initialLocation: Paths.item.settings,
      routes: <RouteBase>[
        GoRoute(
          path: Paths.item.settings,
          builder: (_, _) => const SettingsScreen(),
        ),
        GoRoute(
          path: Paths.changelog.landing,
          builder: (_, _) => const ChangelogScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<StoriesBloc>.value(value: stories),
          BlocProvider<TabCubit>.value(value: tabs),
          BlocProvider<NetworkProxyCubit>.value(value: proxy),
        ],
        child: BlocBuilder<PreferenceCubit, PreferenceState>(
          builder: (BuildContext context, PreferenceState state) {
            L10n.languageCode = state.languageCode;
            return MaterialApp.router(
              routerConfig: router,
              locale: L10n.localeForLanguageCode(state.languageCode),
              supportedLocales: L10n.supportedLocales,
              localeListResolutionCallback: L10n.localeListResolutionCallback,
              localizationsDelegates: L10n.localizationsDelegates,
              theme: AppTheme.theme(
                ColorScheme.fromSeed(seedColor: Palette.deepOrange),
                Font.robotoSlab,
                isDarkModeEnabled: false,
                isTrueDarkModeEnabled: false,
              ),
              builder: (BuildContext context, Widget? child) =>
                  LocaleListener(child: child!),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> selectLanguage(WidgetTester tester, String label) async {
    final Finder dropdown = find.byKey(
      const ValueKey<String>('settings-language-dropdown'),
    );
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    final Finder option = find.text(label).last;
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  void expectSelection<T>(WidgetTester tester, T selected) {
    final Finder dropdown = find.byType(DropdownMenu<T>);
    final DropdownMenu<T> menu = tester.widget<DropdownMenu<T>>(dropdown);
    expect(menu.initialSelection, selected);
    final String expected = menu.dropdownMenuEntries
        .singleWhere((DropdownMenuEntry<T> entry) => entry.value == selected)
        .label;
    // The entry list can update while the selected TextField keeps old text.
    // Assert the displayed selection rather than just the available options.
    final EditableText field = tester.widget<EditableText>(
      find.descendant(of: dropdown, matching: find.byType(EditableText)),
    );
    expect(
      field.controller.text,
      expected,
      reason: '$T in ${L10n.current.localeName}',
    );
  }

  void expectAllSelections(WidgetTester tester) {
    expectSelection<FetchMode>(tester, FetchMode.eager);
    expectSelection<CommentsOrder>(tester, CommentsOrder.oldestFirst);
    expectSelection<DateDisplayFormat>(tester, DateDisplayFormat.timeAgo);
    expectSelection<HackerNewsDataSource>(tester, HackerNewsDataSource.web);
    expectSelection<StoryMarkingMode>(tester, StoryMarkingMode.tap);
    expect(preferences.state.fetchMode, FetchMode.eager);
    expect(preferences.state.order, CommentsOrder.oldestFirst);
    expect(preferences.state.displayDateFormat, DateDisplayFormat.timeAgo);
    expect(preferences.state.dataSource, HackerNewsDataSource.web);
    expect(preferences.state.storyMarkingMode, StoryMarkingMode.tap);
  }

  testWidgets('Split View follows the window while settings stay open', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    final Finder toggle = find.byKey(
      ValueKey<String>(const SplitViewPreference().key),
    );
    expect(toggle, findsOneWidget);
    tester.view.physicalSize = const Size(466, 678);
    await tester.pumpAndSettle();
    expect(toggle, findsNothing);
    tester.view.physicalSize = const Size(951, 669);
    await tester.pumpAndSettle();
    expect(toggle, findsOneWidget);
  });

  testWidgets(
    'account details appear when the profile loads and follow the app language',
    (WidgetTester tester) async {
      final StreamController<AuthState> states = StreamController<AuthState>();
      addTearDown(states.close);
      const AuthState pending = AuthState(
        user: User.emptyWithId('alice'),
        isLoggedIn: true,
        isProfilePending: true,
        status: Status.success,
        agreedToEULA: false,
      );
      whenListen(auth, states.stream, initialState: pending);
      await pumpSettings(tester);
      expect(find.text('alice'), findsOneWidget);

      final User user = User(
        id: 'alice',
        karma: 42,
        created: DateTime(2020, 1, 2).millisecondsSinceEpoch ~/ 1000,
        about: '',
        delay: 0,
      );
      states.add(pending.copyWith(user: user, isProfilePending: false));
      await tester.pumpAndSettle();
      expect(
        find.text('alice, 42 karma, created on Jan 2, 2020'),
        findsOneWidget,
      );

      await selectLanguage(tester, 'Español');
      expect(find.text('alice, ${user.description}'), findsOneWidget);
      expect(find.textContaining('42 de karma'), findsOneWidget);
    },
  );

  testWidgets('story downloads require at least one active story list', (
    WidgetTester tester,
  ) async {
    preferences.update(
      TabOrderPreference.fromTabs(const <StoryType>[StoryType.highlights]),
    );
    await pumpSettings(tester);
    expect(find.text('Download Stories'), findsNothing);

    preferences.update(
      TabOrderPreference.fromTabs(const <StoryType>[StoryType.pool]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Download Stories'), findsOneWidget);
  });

  testWidgets('Language is directly below Theme', (WidgetTester tester) async {
    await pumpSettings(tester);
    await tester.ensureVisible(find.byType(LanguageSettings));
    await tester.pumpAndSettle();
    final Finder theme = find.widgetWithText(ListTile, 'Theme');
    expect(
      tester.getTopLeft(find.byType(LanguageSettings)).dy,
      closeTo(tester.getBottomLeft(theme).dy, 0.01),
    );
    expect(
      find.descendant(
        of: find.byType(LanguageSettings),
        matching: find.byIcon(Icons.language),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('explicit non-English app languages append an English hint', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    final Finder language = find.byType(LanguageSettings);
    expect(
      find.descendant(of: language, matching: find.text('Language')),
      findsOneWidget,
    );

    await selectLanguage(tester, 'Español');
    expect(
      find.descendant(of: language, matching: find.text('Idioma (Language)')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(TranslationLanguageSettings),
        matching: find.text('Translation Language'.i18n),
      ),
      appFlavor == 'play' ? findsOneWidget : findsNothing,
    );

    await selectLanguage(tester, '日本語');
    expect(
      find.descendant(of: language, matching: find.text('言語 (Language)')),
      findsOneWidget,
    );

    await selectLanguage(tester, 'English');
    expect(
      find.descendant(of: language, matching: find.text('Language')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: language,
        matching: find.textContaining('(Language)'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  }, tags: 'android-flavor');

  testWidgets('System default omits the hint for a non-English device', (
    WidgetTester tester,
  ) async {
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    preferences.update(const LanguagePreference());
    await pumpSettings(tester);

    expect(preferences.state.languageCode, isEmpty);
    expect(L10n.current.localeName, 'ja');
    final Finder language = find.byType(LanguageSettings);
    expect(
      find.descendant(of: language, matching: find.text('言語')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: language,
        matching: find.textContaining('(Language)'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('only builds with translation show controls below Language', (
    WidgetTester tester,
  ) async {
    // A backup can restore a target language even in the F-Droid build.
    preferences.update(const TranslationLanguagePreference(val: 'fr'));
    await pumpSettings(tester);
    final Finder translation = find.byType(TranslationSettings);
    if (appFlavor != 'play') {
      expect(find.byType(LanguageSettings), findsOneWidget);
      expect(translation, findsNothing);
      expect(find.byType(TranslationLanguageSettings), findsNothing);
      expect(find.text('Show Translations Automatically'), findsNothing);
      return;
    }
    await tester.ensureVisible(translation);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(translation).dy,
      closeTo(tester.getBottomLeft(find.byType(LanguageSettings)).dy, 0.01),
    );
    final Finder divider = find.descendant(
      of: translation,
      matching: find.text('Translation'),
    );
    final Finder language = find.byType(TranslationLanguageSettings);
    final Finder automatic = find.byKey(
      const ValueKey<String>('showTranslationsAutomaticallyPreference'),
    );
    expect(divider, findsOneWidget);
    expect(automatic, findsOneWidget);
    expect(
      tester.getBottomLeft(divider).dy,
      lessThanOrEqualTo(tester.getTopLeft(language).dy),
    );
    expect(
      tester.getBottomLeft(language).dy,
      lessThanOrEqualTo(tester.getTopLeft(automatic).dy),
    );
    expect(tester.takeException(), isNull);
  }, tags: 'android-flavor');

  testWidgets('iOS keeps comment translation in the Runner scheme', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    expect(find.byType(TranslationSettings), findsOneWidget);
    expect(find.byType(TranslationLanguageSettings), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Filter Domains is directly above Filter Keywords', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    final Finder domains = find.widgetWithText(ListTile, 'Filter Domains');
    final Finder keywords = find.widgetWithText(ListTile, 'Filter Keywords');
    await tester.ensureVisible(keywords);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(domains).dy,
      closeTo(tester.getTopLeft(keywords).dy, 0.01),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('only developers can reset the changelog dialog for one launch', (
    WidgetTester tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Hacki',
      packageName: 'com.jiaqifeng.hacki',
      version: '6.0.0',
      buildNumber: '600',
      buildSignature: '',
    );
    final PreferenceRepository repository = PreferenceRepository();
    locator.registerSingleton<PreferenceRepository>(repository);
    repository.markTourAsCompleted();
    expect(await repository.recordAppLaunch(), '6.0.0');
    expect(await repository.recordAppLaunch(), isNull);

    await pumpSettings(tester);
    final Finder reset = find.widgetWithText(
      ListTile,
      'Reset Changelog Dialog',
    );
    expect(reset, findsNothing);

    preferences.update(const DevMode(val: true));
    await tester.pumpAndSettle();
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    final Finder discovery = find.widgetWithText(
      ListTile,
      'Reset Feature Discovery',
    );
    expect(
      tester.getBottomLeft(reset).dy,
      closeTo(tester.getTopLeft(discovery).dy, 0.01),
    );

    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(await repository.hasSeenTour, isTrue);
    expect(await repository.recordAppLaunch(), '6.0.0');
    expect(await repository.recordAppLaunch(), isNull);
  });

  testWidgets('Changelog opens from the tile directly above About', (
    WidgetTester tester,
  ) async {
    final GoRouter router = await pumpSettings(tester);
    final State<StatefulWidget> originalSettings = tester.state(
      find.byType(SettingsView),
    );
    final Finder changelog = find.widgetWithText(ListTile, 'Changelog');
    final Finder about = find.byType(AboutHackiListTile);
    await tester.ensureVisible(changelog);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(changelog).dy,
      closeTo(tester.getTopLeft(about).dy, 0.01),
    );

    await tester.tap(changelog);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/changelog');
    expect(find.byType(ChangelogScreen), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Changelog'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, Paths.item.settings);
    expect(tester.state(find.byType(SettingsView)), same(originalSettings));
    expect(changelog.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all selected dropdown labels follow the language picker', (
    WidgetTester tester,
  ) async {
    await pumpSettings(tester);
    final State<StatefulWidget> originalSettings = tester.state(
      find.byType(SettingsView),
    );
    expectAllSelections(tester);

    await selectLanguage(tester, 'Español');
    expect(preferences.state.languageCode, 'es');
    expectAllSelections(tester);

    await selectLanguage(tester, 'Français');
    expect(preferences.state.languageCode, 'fr');
    expectAllSelections(tester);

    await selectLanguage(tester, '繁體中文');
    expect(preferences.state.languageCode, 'zh_TW');
    expect(L10n.current.localeName, 'zh_TW');
    expectAllSelections(tester);

    await selectLanguage(tester, '简体中文');
    expect(preferences.state.languageCode, 'zh');
    expect(L10n.current.localeName, 'zh');
    expectAllSelections(tester);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    await selectLanguage(tester, 'System default'.i18n);
    expect(preferences.state.languageCode, isEmpty);
    expect(L10n.current.localeName, 'ja');
    expectAllSelections(tester);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ar'),
    ];
    await tester.pumpAndSettle();
    // Removed languages use the English fallback in System mode.
    expect(L10n.current.localeName, 'en');
    expectAllSelections(tester);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hant',
        countryCode: 'HK',
      ),
    ];
    await tester.pumpAndSettle();
    expect(preferences.state.languageCode, isEmpty);
    expect(
      Localizations.localeOf(tester.element(find.byType(LanguageSettings))),
      const Locale('zh', 'TW'),
    );
    expect(L10n.current.localeName, 'zh_TW');
    expectAllSelections(tester);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('zh', 'CN'),
    ];
    await tester.pumpAndSettle();
    expect(preferences.state.languageCode, isEmpty);
    expect(L10n.current.localeName, 'zh');
    expectAllSelections(tester);
    expect(tester.state(find.byType(SettingsView)), same(originalSettings));
    expect(tester.takeException(), isNull);
  });
}
