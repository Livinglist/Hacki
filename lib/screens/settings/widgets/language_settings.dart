import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Selects an explicit app language, or follows the phone's language settings.
class LanguageSettings extends StatelessWidget {
  const LanguageSettings({super.key});

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.languageCode != current.languageCode,
      builder: (BuildContext context, PreferenceState state) {
        L10n.watch(context);
        final String languageCode =
            L10n.localeForLanguageCode(state.languageCode)?.languageCode ?? '';
        return ListTile(
          leading: const Icon(Icons.language),
          title: Text('Language'.i18n),
          subtitle: DropdownButton<String>(
            key: const ValueKey<String>('settings-language-dropdown'),
            value: languageCode,
            isExpanded: true,
            items: <DropdownMenuItem<String>>[
              DropdownMenuItem<String>(
                value: '',
                child: Text(
                  'System default (phone language)'.i18n,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final Locale locale in AppLocalizations.supportedLocales)
                DropdownMenuItem<String>(
                  value: locale.languageCode,
                  child: Text(
                    L10n.languageNames[locale.languageCode] ??
                        locale.languageCode,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (String? languageCode) {
              if (languageCode == null) return;
              HapticFeedbackUtils.selection();
              context.read<PreferenceCubit>().update(
                LanguagePreference(val: languageCode),
              );
            },
          ),
        );
      },
    );
  }
}
