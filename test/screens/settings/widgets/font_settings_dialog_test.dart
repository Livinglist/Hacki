import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
    preferences.update(const LanguagePreference(val: 'zh'));
    await openDialog(tester);
    for (final String language in <String>['zh', 'zh_TW', 'ja', 'ko']) {
      preferences.update(LanguagePreference(val: language));
      await tester.pumpAndSettle();
      expect(find.text(Font.notoSansCJK.uiLabel), findsOneWidget);
      expect(find.text(Font.notoSerifCJK.uiLabel), findsOneWidget);
      expect(find.text('中文・日本語・한국어'), findsNWidgets(2));
      expect(find.byType(RadioListTile<Font>), findsNWidgets(10));
    }

    preferences.update(const LanguagePreference(val: 'en'));
    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('ja'),
    ];
    await tester.pumpAndSettle();
    expect(find.byType(RadioListTile<Font>), findsNWidgets(8));
    expect(find.text(Font.notoSansCJK.uiLabel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system language changes refresh the open picker', (
    WidgetTester tester,
  ) async {
    setDeviceLanguage(tester, const Locale('zh', 'CN'));
    await openDialog(tester);
    for (final Locale locale in <Locale>[
      const Locale('zh', 'CN'),
      const Locale('zh', 'TW'),
      const Locale('ja'),
      const Locale('ko'),
    ]) {
      tester.binding.platformDispatcher.localesTestValue = <Locale>[locale];
      await tester.pumpAndSettle();
      expect(find.text(Font.notoSansCJK.uiLabel), findsOneWidget);
      expect(find.text(Font.notoSerifCJK.uiLabel), findsOneWidget);
      expect(find.byType(RadioListTile<Font>), findsNWidgets(10));
    }

    tester.binding.platformDispatcher.localesTestValue = <Locale>[
      const Locale('en'),
    ];
    await tester.pumpAndSettle();
    expect(find.text(Font.notoSansCJK.uiLabel), findsNothing);
    expect(find.byType(RadioListTile<Font>), findsNWidgets(8));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a chosen CJK family persists and stays selected after language changes',
    (WidgetTester tester) async {
      setDeviceLanguage(tester, const Locale('ja'));
      await openDialog(tester);
      await tester.tap(find.text(Font.notoSerifCJK.uiLabel));
      await tester.pumpAndSettle();
      expect(preferences.state.font, Font.notoSerifCJK);
      // The repository's storage future was created outside the fake clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      final SharedPreferences stored = await SharedPreferences.getInstance();
      expect(stored.getInt(FontPreference().key), Font.notoSerifCJK.index);
      expect(
        Theme.of(
          tester.element(find.byType(FontSettingsDialog)),
        ).textTheme.bodyMedium?.fontFamily,
        Font.notoSerifCJK.family,
      );

      preferences.update(const LanguagePreference(val: 'en'));
      await tester.pumpAndSettle();
      expect(find.text(Font.notoSerifCJK.uiLabel), findsOneWidget);
      expect(find.text(Font.notoSansCJK.uiLabel), findsNothing);
      expect(
        tester
            .widget<RadioGroup<Font>>(find.byType(RadioGroup<Font>))
            .groupValue,
        Font.notoSerifCJK,
      );

      final PreferenceCubit restarted = PreferenceCubit(
        preferenceRepository: PreferenceRepository(),
      );
      await restarted.stream.firstWhere(
        (PreferenceState state) => state.status == Status.success,
      );
      expect(restarted.state.font, Font.notoSerifCJK);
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

  final Map<Locale, String> samples = <Locale, String>{
    const Locale('zh'): '中文字体',
    const Locale('zh', 'TW'): '中文字體',
    const Locale('ja'): '日本語のカタカナ',
    const Locale('ko'): '한국어 글꼴',
  };
  const List<Font> cjkFonts = <Font>[Font.notoSansCJK, Font.notoSerifCJK];
  test(
    'exactly two CJK families bundle only regular faces for synthetic bold',
    () async {
      final List<dynamic> manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json'))
              as List<dynamic>;
      expect(Font.values.where((Font font) => font.isCjk), cjkFonts);
      final List<Map<String, dynamic>> families = manifest
          .cast<Map<String, dynamic>>()
          .where(
            (Map<String, dynamic> entry) =>
                (entry['family'] as String).contains('CJK'),
          )
          .toList();
      expect(families, hasLength(2));
      for (final Font font in cjkFonts) {
        final Map<String, dynamic> family = families.singleWhere(
          (Map<String, dynamic> entry) => entry['family'] == font.family,
        );
        final List<dynamic> faces = family['fonts'] as List<dynamic>;
        expect(faces, hasLength(1));
        final Map<String, dynamic> face = faces.single as Map<String, dynamic>;
        expect(face['asset'], endsWith('${font.family}-Regular.otf'));
        expect(face['weight'] ?? 400, 400);
      }
    },
  );
  for (final MapEntry<Locale, String> sample in samples.entries) {
    test(
      '${sample.key} renders distinct sans, serif and synthetic bold glyphs',
      () async {
        final Uint8List sans = await _render(
          sample.value,
          Font.notoSansCJK,
          FontWeight.normal,
          sample.key,
        );
        final Uint8List serif = await _render(
          sample.value,
          Font.notoSerifCJK,
          FontWeight.normal,
          sample.key,
        );
        final Uint8List sansBold = await _render(
          sample.value,
          Font.notoSansCJK,
          FontWeight.bold,
          sample.key,
        );
        final Uint8List serifBold = await _render(
          sample.value,
          Font.notoSerifCJK,
          FontWeight.bold,
          sample.key,
        );
        expect(listEquals(sans, serif), isFalse);
        expect(listEquals(sansBold, serifBold), isFalse);
        expect(listEquals(sans, sansBold), isFalse);
        expect(listEquals(serif, serifBold), isFalse);
      },
    );
  }
  for (final Font font in cjkFonts) {
    test('${font.uiLabel} preserves all four regional Han forms', () async {
      final List<Uint8List> images = <Uint8List>[];
      for (final Locale locale in samples.keys) {
        images.add(await _render('返曜', font, FontWeight.normal, locale));
      }
      for (int first = 0; first < images.length; first++) {
        for (int second = first + 1; second < images.length; second++) {
          expect(
            listEquals(images[first], images[second]),
            isFalse,
            reason:
                '${samples.keys.elementAt(first)} and '
                '${samples.keys.elementAt(second)} '
                'must use distinct locl forms',
          );
        }
      }
    });
  }

  testWidgets('Text inherits regional Han forms from the app locale', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<Locale> locale = ValueNotifier<Locale>(
      const Locale('zh'),
    );
    addTearDown(locale.dispose);
    final GlobalKey sampleKey = GlobalKey();
    await tester.pumpWidget(
      ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (BuildContext context, Locale value, Widget? child) =>
            MaterialApp(
              locale: value,
              supportedLocales: L10n.supportedLocales,
              localeListResolutionCallback: L10n.localeListResolutionCallback,
              localizationsDelegates: L10n.localizationsDelegates,
              theme: AppTheme.theme(
                ColorScheme.fromSeed(seedColor: Palette.deepOrange),
                Font.notoSerifCJK,
                isDarkModeEnabled: false,
                isTrueDarkModeEnabled: false,
              ),
              home: Scaffold(
                body: Center(
                  child: RepaintBoundary(
                    key: sampleKey,
                    child: const Text('返曜', style: TextStyle(fontSize: 32)),
                  ),
                ),
              ),
            ),
      ),
    );
    final List<Uint8List> images = <Uint8List>[];
    for (final Locale value in samples.keys) {
      locale.value = value;
      await tester.pumpAndSettle();
      final RenderRepaintBoundary boundary =
          sampleKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final Uint8List? pixels = await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage();
        final ByteData data = (await image.toByteData())!;
        image.dispose();
        return data.buffer.asUint8List();
      });
      images.add(pixels!);
    }
    for (int first = 0; first < images.length; first++) {
      for (int second = first + 1; second < images.length; second++) {
        expect(listEquals(images[first], images[second]), isFalse);
      }
    }
    expect(tester.takeException(), isNull);
  });
}

Future<Uint8List> _render(
  String text,
  Font font,
  FontWeight weight,
  Locale locale,
) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: font.family,
          locale: locale,
          fontSize: 32,
          fontWeight: weight,
          color: Palette.black,
        ),
      ),
      locale: locale,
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
