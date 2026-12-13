import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/settings/widgets/widgets.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../mocks/mocks.dart';

void main() {
  late PreferenceCubit preferences;
  const MethodChannel channel = MethodChannel('hacki/translation');

  List<MethodCall> mockLanguageSupport(WidgetTester tester, bool supported) {
    final List<MethodCall> calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      MethodCall call,
    ) async {
      calls.add(call);
      return supported;
    });
    return calls;
  }

  setUp(() async {
    L10n.reset();
    HapticFeedbackUtils.enabled = false;
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{});
    preferences = PreferenceCubit(preferenceRepository: PreferenceRepository());
    await preferences.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
  });

  tearDown(() async {
    await preferences.close();
    HapticFeedbackUtils.enabled = true;
    L10n.reset();
    await locator.reset();
  });

  Future<void> pumpSetting(WidgetTester tester, {bool grouped = false}) async {
    await tester.pumpWidget(
      BlocProvider<PreferenceCubit>.value(
        value: preferences,
        child: MaterialApp(
          home: Scaffold(
            body: grouped
                ? const TranslationSettings()
                : const TranslationLanguageSettings(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openTargets(WidgetTester tester) async {
    await tester.tap(
      find.byKey(
        const ValueKey<String>('settings-translation-language-dropdown'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> selectTarget(WidgetTester tester, String label) async {
    await openTargets(tester);
    final Finder option = find.text(label).last;
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  testWidgets('starts Off and explains on-device model downloads', (
    WidgetTester tester,
  ) async {
    await pumpSetting(tester);

    expect(find.text('Translation Language'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(
      find.text(
        'Translate comments on device. Language models may need to download.',
      ),
      findsOneWidget,
    );
    final Finder description = find.text(
      'Translate comments on device. Language models may need to download.',
    );
    expect(
      tester.getBottomLeft(find.text('Translation Language')).dy,
      lessThanOrEqualTo(tester.getTopLeft(description).dy),
    );
    expect(
      tester.getBottomLeft(description).dy,
      lessThanOrEqualTo(
        tester
            .getTopLeft(
              find.byKey(
                const ValueKey<String>(
                  'settings-translation-language-dropdown',
                ),
              ),
            )
            .dy,
      ),
    );
    expect(preferences.state.translationLanguageCode, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('native labels select explicit targets and Off clears them', (
    WidgetTester tester,
  ) async {
    await pumpSetting(tester);

    await selectTarget(tester, 'हिन्दी');
    expect(preferences.state.translationLanguageCode, 'hi');
    expect(find.text('हिन्दी'), findsOneWidget);

    await selectTarget(tester, '简体中文');
    expect(preferences.state.translationLanguageCode, 'zh-Hans');
    expect(find.text('简体中文'), findsOneWidget);

    await selectTarget(tester, 'Off');
    expect(preferences.state.translationLanguageCode, isEmpty);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    expect(prefs.getString(const TranslationLanguagePreference().key), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English is not offered and a saved English target shows Off', (
    WidgetTester tester,
  ) async {
    expect(
      TranslationLanguageSettings.languageNames.containsKey('en'),
      isFalse,
    );
    preferences.update(const TranslationLanguagePreference(val: 'en'));
    await pumpSetting(tester);

    expect(find.text('Off'), findsOneWidget);
    await openTargets(tester);
    expect(find.text('English'), findsNothing);
    expect(find.text('Deutsch'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android only offers Simplified Chinese without a native check', (
    WidgetTester tester,
  ) async {
    final List<MethodCall> calls = mockLanguageSupport(tester, true);
    await pumpSetting(tester);
    await openTargets(tester);
    expect(find.text('简体中文'), findsOneWidget);
    expect(find.text('繁體中文'), findsNothing);
    expect(calls, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('iOS hides Traditional Chinese for an unsupported pair', (
    WidgetTester tester,
  ) async {
    final List<MethodCall> calls = mockLanguageSupport(tester, false);
    await pumpSetting(tester);
    await openTargets(tester);
    expect(find.text('简体中文'), findsOneWidget);
    expect(find.text('繁體中文'), findsNothing);
    expect(calls.single.method, 'isLanguageSupported');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('iOS checks support once and saves the Traditional script', (
    WidgetTester tester,
  ) async {
    final List<MethodCall> calls = mockLanguageSupport(tester, true);
    await pumpSetting(tester);
    await selectTarget(tester, '繁體中文');
    expect(preferences.state.translationLanguageCode, 'zh-Hant');
    expect(preferences.state.languageCode, isEmpty);
    expect(find.text('繁體中文'), findsOneWidget);
    expect(calls.single.method, 'isLanguageSupported');
    expect(calls.single.arguments, <String, String>{
      'targetLanguage': 'zh-Hant',
    });

    final PopupMenuButton<String> menu = tester.widget<PopupMenuButton<String>>(
      find.byKey(
        const ValueKey<String>('settings-translation-language-dropdown'),
      ),
    );
    expect(menu.initialValue, 'zh-Hant');

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    expect(
      prefs.getString(const TranslationLanguagePreference().key),
      'zh-Hant',
    );
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('automatic display persists independently of the target', (
    WidgetTester tester,
  ) async {
    await pumpSetting(tester, grouped: true);
    final Finder automatic = find.byKey(
      const ValueKey<String>('showTranslationsAutomaticallyPreference'),
    );
    expect(find.text('Translation'), findsOneWidget);
    expect(automatic, findsOneWidget);
    expect(tester.widget<SwitchListTile>(automatic).value, isTrue);
    expect(preferences.state.translationLanguageCode, isEmpty);

    await tester.tap(automatic);
    await tester.pumpAndSettle();
    expect(preferences.state.shouldShowTranslationsAutomatically, isFalse);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    expect(
      prefs.getBool(const ShowTranslationsAutomaticallyPreference().key),
      isFalse,
    );

    await selectTarget(tester, 'Français');
    expect(preferences.state.translationLanguageCode, 'fr');
    expect(tester.widget<SwitchListTile>(automatic).value, isFalse);

    await tester.tap(automatic);
    await tester.pumpAndSettle();
    expect(preferences.state.shouldShowTranslationsAutomatically, isTrue);
    expect(preferences.state.translationLanguageCode, 'fr');
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracks the persisted target independently of the app language', (
    WidgetTester tester,
  ) async {
    preferences
      ..update(const TranslationLanguagePreference(val: 'fr'))
      ..update(const LanguagePreference(val: 'ja'));
    await pumpSetting(tester);

    expect(find.text('Français'), findsOneWidget);
    final PopupMenuButton<String> menu = tester.widget<PopupMenuButton<String>>(
      find.byKey(
        const ValueKey<String>('settings-translation-language-dropdown'),
      ),
    );
    expect(menu.initialValue, 'fr');

    preferences.update(const TranslationLanguagePreference());
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Français'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
