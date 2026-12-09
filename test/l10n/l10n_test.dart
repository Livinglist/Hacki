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
    expect(find.text('Language'.i18n), findsOneWidget);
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
    final Finder systemOption = find
        .text('System default (phone language)'.i18n)
        .last;
    await tester.ensureVisible(systemOption);
    await tester.pumpAndSettle();
    await tester.tap(systemOption);
    await tester.pumpAndSettle();
    expect(cubit.state.languageCode, isEmpty);
    expect(
      Localizations.localeOf(
        tester.element(find.byType(LanguageSettings)),
      ).languageCode,
      'ar',
    );
    expect(
      Directionality.of(tester.element(find.byType(LanguageSettings))),
      TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown persisted language displays System safely', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      const LanguagePreference().key: 'unsupported',
    });
    final PreferenceCubit cubit = await loadCubit();
    await tester.pumpWidget(_testApp(cubit));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .value,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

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
        expect(find.text('Language'.i18n), findsOneWidget);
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
      L10n.supportedLocales.map((Locale locale) => locale.languageCode).toSet(),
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
