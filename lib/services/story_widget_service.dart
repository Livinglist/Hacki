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
    try {
      await _channel.invokeMethod<void>('updateTheme', theme);
    } on PlatformException catch (error, stackTrace) {
      locator.get<Logger>().w(
        'Failed to update the story widget theme.',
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
