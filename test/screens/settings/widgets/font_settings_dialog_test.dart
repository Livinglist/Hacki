import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/screens/settings/widgets/font_settings_dialog.dart';
import 'package:hacki/styles/styles.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../mocks/mocks.dart';

void main() {
  late PreferenceCubit preferences;

  setUp(() async {
    L10n.reset();
    locator.registerSingleton<Logger>(MockLogger());
    SharedPreferences.setMockInitialValues(<String, Object>{
      const LanguagePreference().key: '',
    });
    preferences = PreferenceCubit(preferenceRepository: PreferenceRepository());
    await preferences.stream.firstWhere(
      (PreferenceState state) => state.status == Status.success,
    );
  });

  tearDown(() async {
    await preferences.close();
    await locator.reset();
    L10n.reset();
  });

  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<PreferenceCubit>.value(
        value: preferences,
        child: BlocBuilder<PreferenceCubit, PreferenceState>(
          builder: (BuildContext context, PreferenceState state) {
            L10n.languageCode = state.languageCode;
            return MaterialApp(
              locale: L10n.localeForLanguageCode(state.languageCode),
              supportedLocales: L10n.supportedLocales,
              localeListResolutionCallback: L10n.localeListResolutionCallback,
              localizationsDelegates: L10n.localizationsDelegates,
              theme: AppTheme.theme(
                ColorScheme.fromSeed(seedColor: Palette.deepOrange),
                state.font,
                isDarkModeEnabled: false,
                isTrueDarkModeEnabled: false,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (BuildContext context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (BuildContext context) =>
                          const FontSettingsDialog(),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  void setDeviceLanguage(WidgetTester tester, Locale locale) {
    tester.binding.platformDispatcher.localesTestValue = <Locale>[locale];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
  }

  testWidgets('explicit app languages offer CJK choices on an English device', (
    WidgetTester tester,
  ) async {
    setDeviceLanguage(tester, const Locale('en'));
    preferences.update(const LanguagePreference(val: 'zh_TW'));
    await openDialog(tester);
    expect(find.text('Noto Sans TC'), findsOneWidget);
    expect(find.text('中文字體預覽'), findsNWidgets(2));
    expect(find.text('Noto Sans SC'), findsNothing);

    preferences.update(const LanguagePreference(val: 'ja'));
    await tester.pumpAndSettle();
    expect(find.text('Noto Sans JP'), findsOneWidget);
    expect(find.text('日本語のフォント'), findsNWidgets(2));
    expect(find.text('Noto Sans TC'), findsNothing);

    preferences.update(const LanguagePreference(val: 'ko'));
    await tester.pumpAndSettle();
    expect(find.text('Noto Sans KR'), findsOneWidget);
    expect(find.text('한국어 글꼴 미리보기'), findsNWidgets(2));

    preferences.update(const LanguagePreference(val: 'en'));
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    await tester.pumpAndSettle();
    expect(find.byType(RadioListTile<Font>), findsNWidgets(8));
    expect(find.text('Noto Sans JP'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system language changes refresh the open picker', (
    WidgetTester tester,
  ) async {
    setDeviceLanguage(tester, const Locale('zh', 'CN'));
    await openDialog(tester);
    expect(find.text('Noto Sans SC'), findsOneWidget);
    expect(find.text('中文字体预览'), findsNWidgets(2));

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('Noto Sans JP'), findsOneWidget);
    expect(find.text('Noto Sans SC'), findsNothing);

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('en'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('Noto Sans JP'), findsNothing);
    expect(find.byType(RadioListTile<Font>), findsNWidgets(8));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a chosen CJK family persists and stays selected after language changes',
    (WidgetTester tester) async {
      setDeviceLanguage(tester, const Locale('ja'));
      await openDialog(tester);
      await tester.tap(find.text('Noto Serif JP'));
      await tester.pumpAndSettle();
      expect(preferences.state.font, Font.notoSerifJP);
      // The repository's storage future was created outside the fake clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      final SharedPreferences stored = await SharedPreferences.getInstance();
      expect(stored.getInt(FontPreference().key), Font.notoSerifJP.index);
      expect(
        Theme.of(
          tester.element(find.byType(FontSettingsDialog)),
        ).textTheme.bodyMedium?.fontFamily,
        Font.notoSerifJP.family,
      );

      preferences.update(const LanguagePreference(val: 'en'));
      await tester.pumpAndSettle();
      expect(find.text('Noto Serif JP'), findsOneWidget);
      expect(find.text('Noto Sans JP'), findsNothing);
      expect(
        tester
            .widget<RadioGroup<Font>>(find.byType(RadioGroup<Font>))
            .groupValue,
        Font.notoSerifJP,
      );

      final PreferenceCubit restarted = PreferenceCubit(
        preferenceRepository: PreferenceRepository(),
      );
      await restarted.stream.firstWhere(
        (PreferenceState state) => state.status == Status.success,
      );
      expect(restarted.state.font, Font.notoSerifJP);
      await restarted.close();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the font picker scrolls on a narrow phone', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    setDeviceLanguage(tester, const Locale('ko'));
    await openDialog(tester);
    final Finder courier = find.text('Courier');
    await tester.ensureVisible(courier);
    await tester.pumpAndSettle();
    await tester.tap(courier);
    await tester.pumpAndSettle();
    expect(preferences.state.font, Font.courier);
    expect(tester.takeException(), isNull);
  });

  final Map<String, List<Font>> samples = <String, List<Font>>{
    '中文字体': <Font>[Font.notoSansSC, Font.notoSerifSC],
    '中文字體': <Font>[Font.notoSansTC, Font.notoSerifTC],
    '日本語の文字': <Font>[Font.notoSansJP, Font.notoSerifJP],
    '한국어 글꼴': <Font>[Font.notoSansKR, Font.notoSerifKR],
  };
  for (final MapEntry<String, List<Font>> entry in samples.entries) {
    test(
      '${entry.key} renders distinct bundled sans, serif and bold glyphs',
      () async {
        final Uint8List sans = await _render(
          entry.key,
          entry.value.first,
          FontWeight.normal,
        );
        final Uint8List serif = await _render(
          entry.key,
          entry.value.last,
          FontWeight.normal,
        );
        final Uint8List sansBold = await _render(
          entry.key,
          entry.value.first,
          FontWeight.bold,
        );
        final Uint8List serifBold = await _render(
          entry.key,
          entry.value.last,
          FontWeight.bold,
        );
        expect(listEquals(sans, serif), isFalse);
        expect(listEquals(sansBold, serifBold), isFalse);
        expect(listEquals(sans, sansBold), isFalse);
        expect(listEquals(serif, serifBold), isFalse);
      },
    );
  }
}

Future<Uint8List> _render(String text, Font font, FontWeight weight) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: font.family,
          fontSize: 32,
          fontWeight: weight,
          color: Palette.black,
        ),
      ),
      textDirection: TextDirection.ltr,
    )
    ..layout()
    ..paint(canvas, Offset.zero)
    ..dispose();
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(400, 80);
  picture.dispose();
  final ByteData bytes = (await image.toByteData())!;
  image.dispose();
  return bytes.buffer.asUint8List();
}
