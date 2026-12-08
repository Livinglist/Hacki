import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/settings/item_menu_settings_screen.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';

class SlideActionSettings extends StatelessWidget {
  const SlideActionSettings({super.key});

  void _showItemMenuSettings(BuildContext context) {
    HapticFeedbackUtils.selection();
    final PreferenceCubit preferenceCubit = context.read<PreferenceCubit>();
    final bool isInBottomSheet =
        getDeviceType(MediaQuery.sizeOf(context)) != DeviceScreenType.mobile;
    final Widget settings = BlocProvider<PreferenceCubit>.value(
      value: preferenceCubit,
      child: ItemMenuSettingsScreen(isInBottomSheet: isInBottomSheet),
    );
    if (isInBottomSheet) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (BuildContext context) => SizedBox(
          height: MediaQuery.sizeOf(context).height - Dimens.pt120,
          child: settings,
        ),
      );
      return;
    }
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => settings));
  }

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<PreferenceCubit, PreferenceState>(
      builder: (BuildContext context, PreferenceState preferenceState) {
        L10n.watch(context);
        final bool swapped = preferenceState.areSlidePanesSwapped;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: Dimens.pt80,
              child: Stack(
                children: <Widget>[
                  Positioned(
                    top: Dimens.pt36,
                    left: Dimens.zero,
                    right: Dimens.zero,
                    child: SizedBox(
                      height: Dimens.pt48,
                      child: Stack(
                        children: <Widget>[
                          AnimatedAlign(
                            duration: AppDurations.ms600,
                            curve: Curves.elasticOut,
                            alignment: swapped
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Dimens.pt16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  _SlideActionMenu(
                                    current: preferenceState.leadingAction,
                                    onChanged: (SlideAction action) {
                                      context.read<PreferenceCubit>().update(
                                        LeadingActionPreference(
                                          val: action.index,
                                        ),
                                      );
                                    },
                                  ),
                                  SizedBoxes.pt16,
                                  _SlideActionMenu(
                                    current: preferenceState.secondaryAction,
                                    onChanged: (SlideAction action) {
                                      context.read<PreferenceCubit>().update(
                                        SecondaryActionPreference(
                                          val: action.index,
                                        ),
                                      );
                                    },
                                  ),
                                  SizedBoxes.pt4,
                                  IconButton(
                                    tooltip:
                                        'settingsCustomizeItemActions'.i18n,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    constraints: const BoxConstraints.tightFor(
                                      width: Dimens.pt48,
                                      height: Dimens.pt48,
                                    ),
                                    icon: const Icon(Icons.more_horiz),
                                    onPressed: () =>
                                        _showItemMenuSettings(context),
                                  ),
                                ].reversedIf(condition: swapped),
                              ),
                            ),
                          ),
                          AnimatedAlign(
                            duration: AppDurations.ms600,
                            curve: Curves.elasticOut,
                            alignment: swapped
                                ? Alignment.centerLeft
                                : Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Dimens.pt16,
                              ),
                              child: _SlideActionMenu(
                                current: preferenceState.trailingAction,
                                onChanged: (SlideAction action) {
                                  context.read<PreferenceCubit>().update(
                                    TrailingActionPreference(val: action.index),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: .center,
                    children: <Widget>[
                      SizedBoxes.pt16,
                      Column(
                        mainAxisSize: .min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('settingsLeadingSlideAction'.i18n),
                        ],
                      ),
                      Expanded(
                        child: Center(
                          heightFactor: 1,
                          child: IconButton(
                            icon: const Icon(Icons.swap_horiz),
                            tooltip: 'settingsSwapSlidePanes'.i18n,
                            constraints: const BoxConstraints.tightFor(
                              width: Dimens.pt48,
                              height: Dimens.pt48,
                            ),
                            style: IconButton.styleFrom(
                              shape: const CircleBorder(),
                            ),
                            onPressed: () {
                              HapticFeedbackUtils.selection();
                              context.read<PreferenceCubit>().update(
                                SwappedSlidePanesPreference(val: !swapped),
                              );
                            },
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: .min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('settingsTrailingSlideAction'.i18n),
                        ],
                      ),
                      SizedBoxes.pt16,
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SlideActionMenu extends StatelessWidget {
  const _SlideActionMenu({required this.current, required this.onChanged});

  final SlideAction current;
  final ValueChanged<SlideAction> onChanged;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final InputBorder? enabledBorder = Theme.of(
      context,
    ).inputDecorationTheme.enabledBorder;
    final BorderSide borderSide = enabledBorder is UnderlineInputBorder
        ? enabledBorder.borderSide
        : BorderSide(color: Theme.of(context).dividerColor);

    return PopupMenuButton<SlideAction>(
      key: ValueKey<SlideAction>(current),
      initialValue: current,
      color: colorScheme.surfaceContainer,
      onSelected: (SlideAction action) {
        HapticFeedbackUtils.selection();
        onChanged(action);
      },
      itemBuilder: (BuildContext context) => SlideAction.displayOrder
          .map(
            (SlideAction val) => PopupMenuItem<SlideAction>(
              value: val,
              child: Row(
                children: <Widget>[
                  Icon(
                    val.icon,
                    color: val == current ? colorScheme.primary : null,
                  ),
                  SizedBoxes.pt12,
                  Text(
                    val.description,
                    style: TextStyle(
                      color: val == current ? colorScheme.primary : null,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Dimens.pt4,
          vertical: Dimens.pt12,
        ),
        decoration: BoxDecoration(border: Border(bottom: borderSide)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(current.icon, color: colorScheme.primary),
            Icon(Icons.arrow_drop_down, color: Theme.of(context).hintColor),
          ],
        ),
      ),
    );
  }
}
