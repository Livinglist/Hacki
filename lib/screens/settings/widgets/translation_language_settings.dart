import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/widgets/settings_popup_menu_trigger.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Selects a comment translation language independently of the app language.
class TranslationLanguageSettings extends StatelessWidget {
  const TranslationLanguageSettings({super.key});

  /// Common targets supported by both native translation providers.
  ///
  /// Keep script tags explicit: Android's provider supports Simplified Chinese
  /// and must not present Traditional Chinese as an interchangeable target.
  static const Map<String, String> languageNames = <String, String>{
    'en': 'English',
    'hi': 'हिन्दी',
    'de': 'Deutsch',
    'es': 'Español',
    'fr': 'Français',
    'ja': '日本語',
    'ko': '한국어',
    'pt': 'Português',
    'zh-Hans': '简体中文',
    'it': 'Italiano',
  };

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.translationLanguageCode != current.translationLanguageCode ||
          previous.languageCode != current.languageCode,
      builder: (BuildContext context, PreferenceState state) {
        final Map<String, String> languages = <String, String>{
          '': 'Off'.i18n,
          ...languageNames,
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
