import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';

class EnterOfflineModeListTile extends StatelessWidget {
  const EnterOfflineModeListTile({super.key});

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<StoriesBloc, StoriesState>(
      buildWhen: (StoriesState previous, StoriesState current) =>
          previous.isOfflineReading != current.isOfflineReading,
      builder: (BuildContext context, StoriesState state) {
        L10n.watch(context);
        return SwitchListTile(
          value: state.isOfflineReading,
          activeThumbColor: Theme.of(context).colorScheme.primary,
          title: Text('settingsOfflineMode'.i18n),
          onChanged: (bool value) {
            HapticFeedbackUtils.light();
            context.read<StoriesBloc>().add(
              value ? StoriesEnterOfflineMode() : StoriesExitOfflineMode(),
            );
            if (value) {
              context.showSnackBar(
                content: 'settingsOfflineModeActivated'.i18n,
              );
            } else {
              context.showSnackBar(
                content: 'settingsOfflineModeDeactivated'.i18n,
              );
            }
          },
        );
      },
    );
  }
}
