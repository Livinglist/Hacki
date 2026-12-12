import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/widgets/translation_language_settings.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Groups the target language and the default display for newly opened threads.
class TranslationSettings extends StatelessWidget {
  const TranslationSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.shouldShowTranslationsAutomatically !=
              current.shouldShowTranslationsAutomatically ||
          previous.languageCode != current.languageCode,
      builder: (BuildContext context, PreferenceState state) {
        const ShowTranslationsAutomaticallyPreference preference =
            ShowTranslationsAutomaticallyPreference();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: Dimens.pt36,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBoxes.pt12,
                  const Flexible(child: Divider()),
                  SizedBoxes.pt12,
                  Text('Translation'.i18n),
                  SizedBoxes.pt12,
                  const Flexible(child: Divider()),
                  SizedBoxes.pt12,
                ],
              ),
            ),
            const TranslationLanguageSettings(),
            SwitchListTile(
              key: ValueKey<String>(preference.key),
              title: Text(preference.title),
              subtitle: Text(preference.subtitle),
              value: state.shouldShowTranslationsAutomatically,
              activeThumbColor: Theme.of(context).colorScheme.primary,
              onChanged: (bool value) {
                HapticFeedbackUtils.light();
                context.read<PreferenceCubit>().update(
                  preference.copyWith(val: value),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
