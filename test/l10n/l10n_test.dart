import 'dart:convert';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/settings/widgets/language_settings.dart';
import 'package:hacki/screens/widgets/centered_text.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mocks/mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    L10n.reset();
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    L10n.reset();
    await locator.reset();
  });

  Future<PreferenceCubit> loadCubit() async {
    final PreferenceCubit cubit = PreferenceCubit(
      preferenceRepository: PreferenceRepository(),
    );
    await cubit.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
    addTearDown(cubit.close);
    return cubit;
  }

  test(
    'resolves device preferences, regional variants and unsupported locales',
    () {
      expect(
        L10n.resolveLocale(<Locale>[const Locale('es', 'MX')]),
        const Locale('es'),
      );
      expect(
        L10n.resolveLocale(<Locale>[
          const Locale('xx'),
          const Locale('fr', 'CA'),
        ]),
        const Locale('fr'),
      );
      expect(
        L10n.resolveLocale(<Locale>[const Locale('xx')]),
        const Locale('en'),
      );
      expect(L10n.resolveLocale(<Locale>[]), const Locale('en'));
      expect(
        L10n.resolveLocale(<Locale>[const Locale('fr')], override: 'ja'),
        const Locale('ja'),
      );
      expect(
        L10n.resolveLocale(<Locale>[const Locale('fr')], override: 'invalid'),
        const Locale('fr'),
      );
    },
  );

  test(
    'language override survives reload and reset restores device default',
    () async {
      final PreferenceCubit original = await loadCubit();
      expect(original.state.languageCode, isEmpty);
      original.update(const LanguagePreference(val: 'fr'));
      final PreferenceCubit restored = await loadCubit();
      expect(restored.state.languageCode, 'fr');
      restored.restoreDefaultSettings();
      expect((await loadCubit()).state.languageCode, isEmpty);
    },
  );

  test('Chinese phone scripts take precedence over regional defaults', () {
    const List<(Locale, String)> cases = <(Locale, String)>[
      (Locale('zh'), 'zh'),
      (Locale('zh', 'CN'), 'zh'),
      (Locale('zh', 'SG'), 'zh'),
      (Locale('zh', 'TW'), 'zh_TW'),
      (Locale('zh', 'HK'), 'zh_TW'),
      (Locale('zh', 'MO'), 'zh_TW'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), 'zh_TW'),
      (
        Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
          countryCode: 'CN',
        ),
        'zh_TW',
      ),
      (
        Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'TW',
        ),
        'zh',
      ),
      (
        Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'HK',
        ),
        'zh',
      ),
    ];
    for (final (Locale locale, String code) in cases) {
      expect(
        L10n.resolveLocale(<Locale>[
          const Locale('unsupported'),
          locale,
          const Locale('ja'),
        ]),
        L10n.localeForLanguageCode(code),
        reason: locale.toLanguageTag(),
      );
    }
    expect(
      L10n.resolveLocale(<Locale>[const Locale('zh', 'TW')], override: 'zh'),
      const Locale('zh'),
    );
    expect(
      L10n.resolveLocale(<Locale>[const Locale('zh', 'CN')], override: 'zh_TW'),
      const Locale('zh', 'TW'),
    );
  });

  test('Flutter device resolution remains separate from the app override', () {
    L10n.languageCode = 'zh';
    expect(
      L10n.localeListResolutionCallback(<Locale>[
        const Locale('ja'),
      ], L10n.supportedLocales),
      const Locale('ja'),
    );
    expect(
      L10n.resolveLocale(<Locale>[const Locale('ja')]),
      const Locale('zh'),
    );
  });

  test('unsupported Arabic follows the next phone language or English', () {
    expect(L10n.localeForLanguageCode('ar'), isNull);
    expect(
      L10n.resolveLocale(<Locale>[const Locale('ar')]),
      const Locale('en'),
    );
    expect(
      L10n.resolveLocale(<Locale>[const Locale('ar'), const Locale('fr')]),
      const Locale('fr'),
    );
    expect(
      L10n.resolveLocale(<Locale>[const Locale('de')], override: 'ar'),
      const Locale('de'),
    );
  });

  testWidgets(
    'both Chinese choices persist and System follows script changes',
    (WidgetTester tester) async {
      tester.binding.platformDispatcher.localesTestValue = <Locale>[
        const Locale('zh', 'CN'),
      ];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      final PreferenceCubit cubit = await loadCubit();
      await tester.pumpWidget(_testApp(cubit));
      await tester.pumpAndSettle();
      expect(L10n.current.localeName, 'zh');
      expect(find.text('语言'), findsOneWidget);

      Future<void> select(String label) async {
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-language-dropdown')),
        );
        await tester.pumpAndSettle();
        final Finder option = find.text(label).last;
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      await select('繁體中文');
      expect(cubit.state.languageCode, 'zh_TW');
      expect((await loadCubit()).state.languageCode, 'zh_TW');
      expect(L10n.current.localeName, 'zh_TW');
      expect(find.text('語言 (Language)'), findsOneWidget);
      final BuildContext traditional = tester.element(
        find.byType(LanguageSettings),
      );
      expect(Localizations.localeOf(traditional), const Locale('zh', 'TW'));
      expect(MaterialLocalizations.of(traditional).selectAllButtonLabel, '全選');

      tester.binding.platformDispatcher.localesTestValue = <Locale>[
        const Locale('fr'),
      ];
      await tester.pumpAndSettle();
      expect(L10n.current.localeName, 'zh_TW');

      await select('简体中文');
      expect(cubit.state.languageCode, 'zh');
      expect((await loadCubit()).state.languageCode, 'zh');
      expect(L10n.current.localeName, 'zh');
      expect(find.text('语言 (Language)'), findsOneWidget);

      tester.binding.platformDispatcher.localesTestValue = <Locale>[
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ];
      await select('System default'.i18n);
      expect(cubit.state.languageCode, isEmpty);
      expect(L10n.current.localeName, 'zh_TW');
      expect(find.text('語言'), findsOneWidget);

      tester.binding.platformDispatcher.localesTestValue = <Locale>[
        const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'TW',
        ),
      ];
      await tester.pumpAndSettle();
      expect(L10n.current.localeName, 'zh');
      expect(find.text('语言'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('background lookups use the full saved Chinese catalog code', () {
    L10n.languageCode = 'zh_TW';
    expect(L10n.current.localeName, 'zh_TW');
    expect('Language'.i18n, '語言');
    L10n.languageCode = 'zh';
    expect('Language'.i18n, '语言');
    L10n.languageCode = 'zh_TW';
    expect('Language'.i18n, '語言');
  });

  testWidgets('picker switches immediately and System tracks device changes', (
    WidgetTester tester,
  ) async {
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('fr', 'CA'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final PreferenceCubit cubit = await loadCubit();
    await tester.pumpWidget(_testApp(cubit));
    await tester.pumpAndSettle();
    expect(find.text('Language'.i18n), findsOneWidget);
    expect(
      Localizations.localeOf(
        tester.element(find.byType(LanguageSettings)),
      ).languageCode,
      'fr',
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-language-dropdown')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Español').last);
    await tester.pumpAndSettle();
    expect(cubit.state.languageCode, 'es');
    expect(L10n.current.localeName, 'es');
    expect(find.text('Idioma (Language)'), findsOneWidget);
    // The app-level listener must refresh the const child too.
    expect(find.text('empty'.i18n), findsOneWidget);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ar'),
    ];
    await tester.pumpAndSettle();
    expect(L10n.current.localeName, 'es');

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-language-dropdown')),
    );
    await tester.pumpAndSettle();
    final Finder systemOption = find.text('System default'.i18n).last;
    await tester.ensureVisible(systemOption);
    await tester.pumpAndSettle();
    await tester.tap(systemOption);
    await tester.pumpAndSettle();
    expect(cubit.state.languageCode, isEmpty);
    expect(
      Localizations.localeOf(
        tester.element(find.byType(LanguageSettings)),
      ).languageCode,
      'en',
    );
    expect(
      Directionality.of(tester.element(find.byType(LanguageSettings))),
      TextDirection.ltr,
    );
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    await tester.pumpAndSettle();
    expect(L10n.current.localeName, 'ja');
    expect(find.text('言語'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final String code in <String>['unsupported', 'ar']) {
    testWidgets('unsupported saved language "$code" displays System safely', (
      WidgetTester tester,
    ) async {
      tester.binding.platformDispatcher.localesTestValue = <Locale>[
        const Locale('fr'),
      ];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      SharedPreferences.setMockInitialValues(<String, Object>{
        const LanguagePreference().key: code,
      });
      final PreferenceCubit cubit = await loadCubit();
      await tester.pumpWidget(_testApp(cubit));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PopupMenuButton<String>>(
              find.byType(PopupMenuButton<String>),
            )
            .initialValue,
        isEmpty,
      );
      expect(L10n.current.localeName, 'fr');
      expect(find.text('Langue'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'language picker fits a narrow phone in every supported language',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final PreferenceCubit cubit = await loadCubit();
      await tester.pumpWidget(_testApp(cubit));
      for (final String code in L10n.languageNames.keys) {
        cubit.update(LanguagePreference(val: code));
        await tester.pumpAndSettle();
        final String title = 'Language'.i18n;
        expect(
          find.text(code == 'en' ? title : '$title (Language)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: code);
      }
    },
  );

  test('every language contains all original English messages', () {
    final Map<String, dynamic> english = _catalog('en');
    expect(english, isNotEmpty);
    for (final String language in L10n.languageNames.keys) {
      final Map<String, dynamic> catalog = _catalog(language);
      expect(catalog.keys.toSet(), english.keys.toSet(), reason: language);
      for (final String original in english.keys) {
        expect(english[original], original);
        expect(catalog[original], isA<String>(), reason: '$language:$original');
        expect((catalog[original] as String).trim(), isNotEmpty);
      }
    }
    expect(
      L10n.supportedLocales.map(L10n.languageCodeForLocale).toSet(),
      L10n.languageNames.keys.toSet(),
    );
  });
}

Map<String, dynamic> _catalog(String language) =>
    jsonDecode(File('lib/l10n/translations/$language.json').readAsStringSync())
        as Map<String, dynamic>;

Widget _testApp(PreferenceCubit cubit) => BlocProvider<PreferenceCubit>.value(
  value: cubit,
  child: BlocBuilder<PreferenceCubit, PreferenceState>(
    builder: (BuildContext context, PreferenceState state) {
      L10n.languageCode = state.languageCode;
      return MaterialApp(
        locale: L10n.localeForLanguageCode(state.languageCode),
        supportedLocales: L10n.supportedLocales,
        localeListResolutionCallback: L10n.localeListResolutionCallback,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (BuildContext context, Widget? child) =>
            LocaleListener(child: child!),
        home: const Scaffold(
          body: Column(
            children: <Widget>[LanguageSettings(), CenteredText.empty()],
          ),
        ),
      );
    },
  ),
);
