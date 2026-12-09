import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/profile/widgets/centered_message_view.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

class HistoryView extends StatefulWidget {
  const HistoryView({required this.onItemTap, super.key});

  final ValueChanged<Story> onItemTap;

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  final RefreshController _refreshController = RefreshController(
    initialLoadStatus: LoadStatus.noMore,
  );

  @override
  void dispose() {
    _refreshController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<HistoryCubit, HistoryState>(
      builder: (BuildContext context, HistoryState historyState) {
        L10n.watch(context);
        if (historyState.stories.isEmpty) {
          if (historyState.status == Status.inProgress) {
            return const Center(child: CustomCircularProgressIndicator());
          }

          return Column(
            children: <Widget>[
              CenteredMessageView(
                content:
                    'Your latest 50 visited stories will '
                            'show up here.'
                        .i18n,
              ),
            ],
          );
        }

        return BlocBuilder<PreferenceCubit, PreferenceState>(
          builder: (BuildContext context, PreferenceState prefState) {
            L10n.watch(context);
            return ItemsListView<Story>(
              shouldShowWebPreviewOnStoryTile: prefState.isRichStoryTileEnabled,
              shouldShowMetadataOnStoryTile: prefState.isMetadataEnabled,
              shouldShowPreviewImage: prefState.isStoryTilePreviewImageEnabled,
              shouldShowFavicon: prefState.isFaviconEnabled,
              shouldShowUrl: prefState.isUrlEnabled,
              shouldUseMinimalTileForStory: true,
              shouldEnablePullDown: false,
              refreshController: _refreshController,
              items: historyState.stories,
              onTap: widget.onItemTap,
              onLoadMore: _refreshController.loadNoData,
            );
          },
        );
      },
    );
  }
}
