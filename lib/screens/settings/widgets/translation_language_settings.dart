import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/widgets/settings_popup_menu_trigger.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Selects a comment translation language independently of the app language.
class TranslationLanguageSettings extends StatefulWidget {
  const TranslationLanguageSettings({super.key});

  /// Common targets supported by both native translation providers.
  ///
  /// English is the comment source language, so it is not offered as a target.
  static const Map<String, String> languageNames = <String, String>{
    'hi': 'हिन्दी',
    'de': 'Deutsch',
    'es': 'Español',
    'fr': 'Français',
    'ja': '日本語',
    'ko': '한국어',
    'pt': 'Português',
    'it': 'Italiano',
    'zh-Hans': '简体中文',
  };

  @override
  State<TranslationLanguageSettings> createState() =>
      _TranslationLanguageSettingsState();
}

class _TranslationLanguageSettingsState
    extends State<TranslationLanguageSettings> {
  static const String _traditionalChinese = 'zh-Hant';
  bool _supportsTraditionalChinese = false;

  @override
  void initState() {
    super.initState();
    // Android ML Kit only provides Simplified Chinese.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      unawaited(_checkTraditionalChinese());
    }
  }

  Future<void> _checkTraditionalChinese() async {
    final bool supported = await NativeTranslationService.instance.isAvailable(
      targetLanguage: _traditionalChinese,
    );
    if (mounted && supported) {
      setState(() => _supportsTraditionalChinese = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.translationLanguageCode != current.translationLanguageCode ||
          previous.languageCode != current.languageCode,
      builder: (BuildContext context, PreferenceState state) {
        final Map<String, String> languages = <String, String>{
          '': 'Off'.i18n,
          ...TranslationLanguageSettings.languageNames,
          if (_supportsTraditionalChinese) _traditionalChinese: '繁體中文',
        };
        final String languageCode =
            languages.containsKey(state.translationLanguageCode)
            ? state.translationLanguageCode
            : '';
        final ColorScheme colorScheme = Theme.of(context).colorScheme;
        return ListTile(
          title: Text('Translation Language'.i18n),
          subtitle: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Translate comments on device. '
                        'Language models may need to download.'
                    .i18n,
              ),
              PopupMenuButton<String>(
                key: const ValueKey<String>(
                  'settings-translation-language-dropdown',
                ),
                initialValue: languageCode,
                color: colorScheme.surfaceContainer,
                onSelected: (String languageCode) {
                  HapticFeedbackUtils.selection();
                  context.read<PreferenceCubit>().update(
                    TranslationLanguagePreference(val: languageCode),
                  );
                },
                itemBuilder: (BuildContext context) => languages.entries
                    .map(
                      (MapEntry<String, String> language) =>
                          PopupMenuItem<String>(
                            value: language.key,
                            child: Text(
                              language.value,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    )
                    .toList(),
                child: SettingsPopupMenuTrigger(
                  child: Text(
                    languages[languageCode]!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colorScheme.onSurface),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
