import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class TabBarSettings extends StatefulWidget {
  const TabBarSettings({super.key});

  @override
  State<TabBarSettings> createState() => _TabBarSettingsState();
}

class _TabBarSettingsState extends State<TabBarSettings> {
  static const double height = 60;
  static const double width = 300;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            const SizedBox(width: Dimens.pt16),
            Text('settingsDefaultTabBar'.i18n),
            const Spacer(),
          ],
        ),
        BlocBuilder<TabCubit, TabState>(
          builder: (BuildContext context, TabState state) {
            L10n.watch(context);
            return Center(
              child: SizedBox(
                height: height,
                width: width,
                child: ReorderableListView(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  onReorderItem: context.read<TabCubit>().update,
                  onReorderStart: (_) => HapticFeedbackUtils.light(),
                  children: <Widget>[
                    for (final StoryType tab in state.tabs)
                      InkWell(
                        key: ValueKey<StoryType>(tab),
                        child: SizedBox(
                          width: 60,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(tab.label),
                              const Icon(
                                Icons.drag_handle_outlined,
                                color: Palette.grey,
                                size: TextDimens.pt14,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
