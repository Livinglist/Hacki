import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/cubits/notification/notification_cubit.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/link_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

class InboxView extends StatelessWidget {
  const InboxView({
    required this.refreshController,
    required this.comments,
    required this.unreadCommentsIds,
    required this.onCommentTapped,
    required this.onMarkAllAsReadTapped,
    required this.onLoadMore,
    required this.onRefresh,
    super.key,
  });

  final RefreshController refreshController;
  final List<Comment> comments;
  final List<int> unreadCommentsIds;
  final void Function(Comment) onCommentTapped;
  final VoidCallback onMarkAllAsReadTapped;
  final VoidCallback onLoadMore;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return Column(
      children: <Widget>[
        if (context.read<NotificationCubit>().state.status !=
                Status.inProgress &&
            unreadCommentsIds.isNotEmpty)
          TextButton(
            onPressed: onMarkAllAsReadTapped,
            child: Text('Mark all as read'.i18n),
          ),
        Expanded(
          child: SmartRefresher(
            enablePullUp: true,
            header: WaterDropMaterialHeader(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
            footer: CustomFooter(
              loadStyle: LoadStyle.ShowWhenLoading,
              builder: (BuildContext context, LoadStatus? mode) {
                L10n.watch(context);
                const double height = 55;
                late final Widget body;

                if (mode == LoadStatus.loading) {
                  body = const CustomCircularProgressIndicator();
                } else if (mode == LoadStatus.failed) {
                  body = Text('loading failed.'.i18n);
                } else {
                  body = const SizedBox.shrink();
                }
                return SizedBox(
                  height: height,
                  child: Center(child: body),
                );
              },
            ),
            controller: refreshController,
            onLoading: onLoadMore,
            onRefresh: onRefresh,
            child: ListView(
              children: <Widget>[
                ...comments
                    .map((Comment e) {
                      final NotificationState state = context
                          .read<NotificationCubit>()
                          .state;
                      return <Widget>[
                        Stack(
                          children: <Widget>[
                            if (state.commentFetchingStatus ==
                                    Status.inProgress &&
                                state.tappedCommentId == e.id)
                              Positioned(
                                left: Dimens.zero,
                                right: Dimens.zero,
                                top: Dimens.zero,
                                bottom: Dimens.zero,
                                child: LinearProgressIndicator(
                                  color: Theme.of(
                                    context,
                                  ).primaryColor.withValues(alpha: 0.1),
                                ),
                              ),
                            FadeIn(
                              child: InkWell(
                                onTap: () => onCommentTapped(e),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: Dimens.pt8,
                                    horizontal: Dimens.pt12,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Text(
                                            '{time} from {author}:'.i18nWith(
                                              <String, Object>{
                                                'time': e.timeAgo,
                                                'author': e.by,
                                              },
                                            ),
                                            style: TextStyle(
                                              color: Theme.of(
                                                context,
                                              ).metadataColor,
                                            ),
                                          ),
                                          const SizedBox(width: Dimens.pt12),
                                        ],
                                      ),
                                      Linkify(
                                        text: e.text,
                                        style: TextStyle(
                                          color:
                                              unreadCommentsIds.contains(e.id)
                                              ? Theme.of(
                                                  context,
                                                ).colorScheme.onSurface
                                              : Theme.of(context).readGrey,
                                          fontSize: TextDimens.pt16,
                                        ),
                                        linkStyle: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary
                                              .withValues(
                                                alpha:
                                                    unreadCommentsIds.contains(
                                                      e.id,
                                                    )
                                                    ? 1
                                                    : 0.6,
                                              ),
                                        ),
                                        maxLines: 4,
                                        onOpen: (LinkableElement link) =>
                                            LinkUtils.launch(link.url, context),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: Dimens.zero),
                      ];
                    })
                    .expand((List<Widget> element) => element),
                const SizedBox(height: Dimens.pt40),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
