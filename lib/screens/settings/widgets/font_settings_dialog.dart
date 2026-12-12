import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:material_ui/material_ui.dart';

class FontSettingsDialog extends StatelessWidget {
  const FontSettingsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final Locale locale = Localizations.localeOf(context);
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      buildWhen: (PreferenceState previous, PreferenceState current) =>
          previous.font != current.font,
      builder: (BuildContext context, PreferenceState state) {
        final List<Font> fonts = Font.optionsForLocale(
          locale,
          selected: state.font,
        );
        return AlertDialog(
          scrollable: true,
          content: RadioGroup<Font>(
            groupValue: state.font,
            onChanged: (Font? font) {
              if (font != null) {
                context.read<PreferenceCubit>().update(
                  FontPreference(val: font.index),
                );
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final Font font in fonts)
                  RadioListTile<Font>(
                    value: font,
                    title: Text(
                      font.uiLabel,
                      style: TextStyle(fontFamily: font.family),
                    ),
                    subtitle: font.preview == null
                        ? null
                        : Text(
                            font.preview!,
                            style: TextStyle(fontFamily: font.family),
                          ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
