import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/item_screen.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';
import 'package:share_plus/share_plus.dart';

class PinsScreen extends StatefulWidget {
  const PinsScreen({super.key});

  static const String routeName = 'pins';

  @override
  State<PinsScreen> createState() => _PinsScreenState();
}

class _PinsScreenState extends State<PinsScreen> {
  final RefreshController refreshController = RefreshController();

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    final List<Item> pinnedItems = context.watch<PinCubit>().state.pinnedItems;
    final PreferenceState preferenceState = context
        .watch<PreferenceCubit>()
        .state;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).canvasColor,
        elevation: Dimens.zero,
        title: Text('screenPins'.i18n),
        actions: <Widget>[
          IconButton(
            icon: Icon(
              Icons.delete_sweep_outlined,
              color: pinnedItems.isEmpty ? Palette.grey : null,
            ),
            onPressed: () async {
              if (pinnedItems.isEmpty) return;
              final bool? isConfirmed = await showDialog<bool>(
                context: context,
                builder: (BuildContext context) {
                  L10n.watch(context);
                  return AlertDialog(
                    title: Text('screenRemoveAllPins'.i18n),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => context.pop(false),
                        child: Text('screenCancel'.i18n),
                      ),
                      TextButton(
                        onPressed: () => context.pop(true),
                        child: Text('screenYes'.i18n),
                      ),
                    ],
                  );
                },
              );

              if (context.mounted && (isConfirmed ?? false)) {
                context.read<PinCubit>().removeAll();
                HapticFeedbackUtils.success();
              }
            },
          ),
          IconButton(
            icon: Icon(
              FeatherIcons.share,
              size: Dimens.pt20,
              color: pinnedItems.isEmpty ? Palette.grey : null,
            ),
            onPressed: () async {
              if (pinnedItems.isEmpty) return;

              final String urls = pinnedItems
                  .map(
                    (Item item) =>
                        '''${item is Story ? item.title : item.text}\n${Constants.hackerNewsItemLinkPrefix}${item.id}''',
                  )
                  .join('\n\n');
              final ShareParams params = ShareParams(
                text: urls,
                subject: 'screenPinnedItemsOnHackerNews'.i18n,
              );
              await SharePlus.instance.share(params);
            },
          ),
        ],
      ),
      body: pinnedItems.isEmpty
          ? CenteredText(text: 'screenNoPinsHere'.i18n)
          : ListView(
              children: <Widget>[
                for (final Item item in pinnedItems)
                  FadeIn(
                    child: Slidable(
                      startActionPane: ActionPane(
                        motion: const BehindMotion(),
                        children: <Widget>[
                          CustomSlidableAction(
                            onPressed: (_) {
                              HapticFeedbackUtils.light();
                              context.read<PinCubit>().unpinItem(item);
                            },
                            backgroundColor: Palette.red,
                            foregroundColor: Palette.white,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                if (preferenceState.isRichStoryTileEnabled)
                                  const Icon(Icons.close, size: Dimens.pt24),
                                Text(
                                  'screenUnpin'.i18n,
                                  style: TextStyle(
                                    fontFamily: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium?.fontFamily,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      child: PinnedItemTile(
                        key: ValueKey<String>('${item.id}-PinnedItemTile'),
                        item: item,
                        preferenceState: preferenceState,
                        onTap: () {
                          if (item is Story) {
                            context.onStoryTapped(item);
                          } else {
                            final ItemScreenArgs args = ItemScreenArgs(
                              item: item,
                            );
                            final SplitViewCubit splitViewCubit = context
                                .read<SplitViewCubit>();
                            if (splitViewCubit.state.enabled) {
                              splitViewCubit.updateItemScreenArgs(args);
                            } else {
                              context.push(Paths.item.landing, extra: args);
                            }
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
