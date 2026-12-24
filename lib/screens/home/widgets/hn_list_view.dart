import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/screens.dart' show ItemScreenArgs;
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class HnListView extends StatefulWidget {
  const HnListView({required this.type, required this.header, super.key});

  final StoryType type;
  final Widget header;

  @override
  State<HnListView> createState() => _HnListViewState();
}

class _HnListViewState extends State<HnListView>
    with ItemActionMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final bool offline = context.select(
      (StoriesBloc bloc) => bloc.state.isOfflineReading,
    );
    if (offline) {
      return const Align(
        alignment: Alignment.topCenter,
        child: OfflineBanner(shouldShowExitButton: true),
      );
    }

    return BlocProvider<HnListCubit>(
      key: ValueKey<StoryType>(widget.type),
      create: (_) => HnListCubit(type: widget.type)..load(),
      child: BlocBuilder<HnListCubit, HnListState>(
        builder: (BuildContext context, HnListState state) {
          final HnListCubit cubit = context.read<HnListCubit>();
          final int count = state.comments.length + state.entries.length;
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: NotificationListener<ScrollEndNotification>(
              onNotification: (ScrollEndNotification event) {
                if (event.depth == 0 &&
                    event.metrics.extentAfter == 0 &&
                    event.metrics.extentBefore > 0 &&
                    state.hasMore &&
                    state.status.isSuccessful &&
                    !context
                        .read<PreferenceCubit>()
                        .state
                        .isManualPaginationEnabled) {
                  cubit.load(page: state.page + 1);
                }
                return false;
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: count + 2,
                itemBuilder: (BuildContext context, int index) {
                  if (index == 0) return widget.header;
                  if (index <= count) {
                    return _buildItem(context, state, index - 1);
                  }
                  return Padding(
                    padding: const EdgeInsets.all(Dimens.pt16),
                    child: Center(child: _buildFooter(cubit, state)),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(HnListCubit cubit, HnListState state) {
    if (state.status.isLoading) return const CustomCircularProgressIndicator();
    if (state.status.hasError) {
      return TextButton.icon(
        onPressed: () => cubit.load(page: state.page),
        icon: const Icon(Icons.refresh),
        label: Text('Retry'.i18n),
      );
    }
    if (state.hasMore) {
      return OutlinedButton(
        onPressed: () => cubit.load(page: state.page + 1),
        child: Text(
          'Load Page {page}'.i18nWith(<String, Object>{'page': state.page + 1}),
        ),
      );
    }
    if (state.comments.isEmpty && state.entries.isEmpty) {
      return Text('Nothing found...'.i18n);
    }
    return const SizedBox.shrink();
  }

  Widget _buildItem(BuildContext context, HnListState state, int index) {
    if (widget.type == StoryType.leaders) {
      final String user = state.entries[index];
      return ListTile(
        leading: Text('${index + 1}.'),
        title: Text(user),
        onTap: () => LinkUtils.launch(
          Uri.https('news.ycombinator.com', '/user', <String, String>{
            'id': user,
          }).toString(),
          context,
        ),
      );
    }
    if (widget.type == StoryType.topColors) {
      final String hex = state.entries[index];
      return ListTile(
        leading: CircleAvatar(
          backgroundColor: Color(int.parse('ff${hex.substring(1)}', radix: 16)),
        ),
        title: SelectableText(hex),
      );
    }
    final Comment comment = state.comments[index];
    return CommentTile(
      comment: comment,
      isActionable: false,
      isCollapsable: false,
      isSelectable: false,
      fetchMode: FetchMode.eager,
      onTap: () => goToItemScreen(args: ItemScreenArgs(item: comment)),
    );
  }
}
