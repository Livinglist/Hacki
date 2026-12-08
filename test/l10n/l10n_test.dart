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
    L10n.languageCode = '';
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    L10n.languageCode = '';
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
    expect(
      find.text(
        tester.element(find.byType(LanguageSettings)).l10n.settingsLanguage,
      ),
      findsOneWidget,
    );
    expect(tester.element(find.byType(LanguageSettings)).l10n.localeName, 'fr');

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-language-dropdown')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Español').last);
    await tester.pumpAndSettle();
    expect(cubit.state.languageCode, 'es');
    expect(L10n.current.localeName, 'es');
    expect(
      find.text(
        tester.element(find.byType(LanguageSettings)).l10n.settingsLanguage,
      ),
      findsOneWidget,
    );
    // The const widget must rebuild through its localization dependency.
    expect(find.text(L10n.current.widgetEmpty), findsOneWidget);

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
        .text(L10n.current.settingsFollowSystem)
        .last;
    await tester.ensureVisible(systemOption);
    await tester.pumpAndSettle();
    await tester.tap(systemOption);
    await tester.pumpAndSettle();
    expect(cubit.state.languageCode, isEmpty);
    expect(tester.element(find.byType(LanguageSettings)).l10n.localeName, 'ar');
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
        expect(
          find.text(
            tester.element(find.byType(LanguageSettings)).l10n.settingsLanguage,
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: code);
      }
    },
  );

  test('every language has all messages and matching placeholder metadata', () {
    final Map<String, dynamic> english = _catalog('en');
    final Set<String> keys = english.keys
        .where((String key) => !key.startsWith('@'))
        .toSet();
    for (final String language in L10n.languageNames.keys) {
      final Map<String, dynamic> catalog = _catalog(language);
      expect(catalog['@@locale'], language);
      expect(
        catalog.keys.where((String key) => !key.startsWith('@')).toSet(),
        keys,
        reason: '$language must translate every English message',
      );
      for (final String key in keys) {
        expect(catalog[key], isA<String>(), reason: '$language:$key');
        expect((catalog[key] as String).trim(), isNotEmpty);
        final dynamic metadata = english['@$key'];
        if (metadata is Map<String, dynamic>) {
          expect(catalog['@$key'], metadata, reason: '$language:$key metadata');
        }
      }
    }
    expect(
      AppLocalizations.supportedLocales
          .map((Locale l) => l.languageCode)
          .toSet(),
      L10n.languageNames.keys.toSet(),
    );
  });
}

Map<String, dynamic> _catalog(String language) =>
    jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync())
        as Map<String, dynamic>;

Widget _testApp(PreferenceCubit cubit) => BlocProvider<PreferenceCubit>.value(
  value: cubit,
  child: BlocBuilder<PreferenceCubit, PreferenceState>(
    builder: (BuildContext context, PreferenceState state) {
      L10n.languageCode = state.languageCode;
      return MaterialApp(
        locale: L10n.localeForLanguageCode(state.languageCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: Column(
            children: <Widget>[LanguageSettings(), CenteredText.empty()],
          ),
        ),
      );
    },
  ),
);
