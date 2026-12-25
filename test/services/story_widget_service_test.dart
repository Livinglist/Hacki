import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/models/font.dart';
import 'package:hacki/services/story_widget_service.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('hacki/story_widget');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, dynamic> payload;

  setUp(() {
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      expect(call.method, 'updateTheme');
      payload = jsonDecode(call.arguments as String) as Map<String, dynamic>;
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('passes the story selector to the native widgets', () async {
    const String selector = '#stories .entry';
    final List<MethodCall> calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return null;
    });

    await StoryWidgetService.updateStorySelector(selector);
    expect(calls.single.method, 'updateStorySelector');
    expect(calls.single.arguments, selector);
  });

  test(
    'shares the selected font and both story palettes in system mode',
    () async {
      for (final Font font in Font.values) {
        ThemeData theme(Brightness brightness) => AppTheme.theme(
          ColorScheme.fromSeed(
            seedColor: Palette.deepOrange,
            brightness: brightness,
          ),
          font,
          isDarkModeEnabled: brightness == Brightness.dark,
          isTrueDarkModeEnabled: true,
        );

        final ThemeData light = theme(Brightness.light);
        final ThemeData dark = theme(Brightness.dark);
        await StoryWidgetService.updateTheme(
          light: light,
          dark: dark,
          mode: ThemeMode.system,
        );

        for (final ThemeData expected in <ThemeData>[light, dark]) {
          expect(payload[expected.brightness.name], <String, Object>{
            'font': font.name,
            'background': expected.scaffoldBackgroundColor.toARGB32(),
            'title': expected.textTheme.titleMedium!.color!.toARGB32(),
            'body': expected.textTheme.bodySmall!.color!.toARGB32(),
            'metadata': expected.metadataColor.toARGB32(),
          });
        }
      }
    },
  );

  for (final ThemeMode mode in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
    test('keeps a fixed ${mode.name} theme across system changes', () async {
      final ThemeData light = HackerNewsTheme.theme;
      final ThemeData dark = HackerNewsDarkTheme.theme;
      await StoryWidgetService.updateTheme(
        light: light,
        dark: dark,
        mode: mode,
      );

      final ThemeData expected = mode == ThemeMode.dark ? dark : light;
      expect(payload['light'], payload['dark']);
      expect(payload['light'], containsPair('font', Font.courier.name));
      expect(
        payload['light'],
        containsPair('background', expected.scaffoldBackgroundColor.toARGB32()),
      );
    });
  }
}
