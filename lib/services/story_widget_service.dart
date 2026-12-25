import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/styles/styles.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';

abstract final class StoryWidgetService {
  static const MethodChannel _channel = MethodChannel('hacki/story_widget');

  /// Shares both palettes so widgets can change theme while Hacki is closed.
  static Future<void> updateTheme({
    required ThemeData light,
    required ThemeData dark,
    required ThemeMode mode,
  }) async {
    final String theme = jsonEncode(<String, Object>{
      'light': _palette(mode == ThemeMode.dark ? dark : light),
      'dark': _palette(mode == ThemeMode.light ? light : dark),
    });
    await _send('updateTheme', theme);
  }

  /// Widgets parse web feeds while the app is closed. Share the validated
  /// selector so they can use the same config without fetching it again.
  static Future<void> updateStorySelector(String selector) =>
      _send('updateStorySelector', selector);

  static Future<void> _send(String method, String value) async {
    try {
      await _channel.invokeMethod<void>(method, value);
    } on Exception catch (error, stackTrace) {
      locator.get<Logger>().w(
        'Story widget update failed for $method.',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  static Map<String, Object> _palette(ThemeData theme) {
    final TextTheme text = theme.textTheme;
    return <String, Object>{
      'font': text.titleMedium?.fontFamily ?? '',
      'background': theme.scaffoldBackgroundColor.toARGB32(),
      'title': (text.titleMedium?.color ?? theme.colorScheme.onSurface)
          .toARGB32(),
      'body': (text.bodySmall?.color ?? theme.colorScheme.onSurface).toARGB32(),
      'metadata': theme.metadataColor.toARGB32(),
    };
  }
}
