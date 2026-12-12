import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/widgets/settings_popup_menu_trigger.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Selects an explicit app language, or follows the phone's language settings.
class LanguageSettings extends StatelessWidget {
  const LanguageSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.languageCode != current.languageCode,
      builder: (BuildContext context, PreferenceState state) {
        final String languageCode =
            L10n.localeForLanguageCode(state.languageCode) == null
            ? ''
            : state.languageCode;
        final Map<String, String> languages = <String, String>{
          '': 'System default'.i18n,
          ...L10n.languageNames,
        };
        final ColorScheme colorScheme = Theme.of(context).colorScheme;
        final String title = 'Language'.i18n;
        final bool showEnglishHint =
            languageCode.isNotEmpty && languageCode != 'en';
        return ListTile(
          title: Text(showEnglishHint ? '$title (Language)' : title),
          subtitle: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PopupMenuButton<String>(
              key: const ValueKey<String>('settings-language-dropdown'),
              initialValue: languageCode,
              color: colorScheme.surfaceContainer,
              onSelected: (String languageCode) {
                HapticFeedbackUtils.selection();
                context.read<PreferenceCubit>().update(
                  LanguagePreference(val: languageCode),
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
          ),
        );
      },
    );
  }
}
