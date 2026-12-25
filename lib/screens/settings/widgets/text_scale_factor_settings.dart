import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class TextScaleFactorSettings extends StatelessWidget {
  const TextScaleFactorSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.textScaleFactor != current.textScaleFactor,
      builder: (BuildContext context, PreferenceState state) {
        final String label = state.textScaleFactor == 1
            ? 'system default'.i18n
            : state.textScaleFactor.toString();
        return Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: Dimens.pt16),
                Text(
                  'Text scale factor: {label}'.i18nWith(<String, Object>{
                    'label': label,
                  }),
                ),
                const Spacer(),
              ],
            ),
            Slider(
              value: state.textScaleFactor,
              min: TextScaleFactorPreference.minScale,
              max: TextScaleFactorPreference.maxScale,
              divisions: 7,
              label: label,
              onChanged: (double value) => context
                  .read<PreferenceCubit>()
                  .update(TextScaleFactorPreference(val: value)),
            ),
          ],
        );
      },
    );
  }
}
