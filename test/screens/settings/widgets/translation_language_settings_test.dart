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

  Future<void> selectTarget(WidgetTester tester, String label) async {
    await tester.tap(
      find.byKey(
        const ValueKey<String>('settings-translation-language-dropdown'),
      ),
    );
    await tester.pumpAndSettle();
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
