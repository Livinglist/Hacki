import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/tab_settings_screen.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the current home tabs in order and opens [TabSettingsScreen].
class TabBarSettings extends StatelessWidget {
  const TabBarSettings({super.key});

  void _openSettings(BuildContext context) {
    HapticFeedbackUtils.selection();
    final TabCubit tabs = context.read<TabCubit>();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider<TabCubit>.value(
          value: tabs,
          child: const TabSettingsScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final List<StoryType> tabs = context.select(
      (TabCubit cubit) => cubit.state.tabs,
    );
    return ListTile(
      title: Text('Default tab bar'.i18n),
      onTap: () => _openSettings(context),
      trailing: const Icon(Icons.chevron_right),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: Dimens.pt6),
        // Long translated names can be read in full without shrinking the text.
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: Dimens.pt4,
            children: <Widget>[
              for (final StoryType tab in tabs)
                Container(
                  key: ValueKey<StoryType>(tab),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Dimens.pt8,
                    vertical: Dimens.pt4,
                  ),
                  decoration: ShapeDecoration(
                    color: colors.secondaryContainer,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    tab.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
