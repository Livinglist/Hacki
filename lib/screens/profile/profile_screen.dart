import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/profile/models/models.dart';
import 'package:hacki/screens/profile/widgets/widgets.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  _ProfileScreenState createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with AutomaticKeepAliveClientMixin, ItemActionMixin {
  final RefreshController refreshControllerSubmitted = RefreshController();
  final RefreshController refreshControllerFav = RefreshController();
  final RefreshController refreshControllerNotification = RefreshController();
  final ScrollController scrollController = ScrollController();
  final Throttle throttle = Throttle(delay: AppDurations.twoSeconds);

  PageType? pageType;

  @override
  void dispose() {
    super.dispose();
    refreshControllerSubmitted.dispose();
    refreshControllerFav.dispose();
    refreshControllerNotification.dispose();
    scrollController.dispose();
    throttle.dispose();
  }

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    pageType ??= context.read<AuthBloc>().state.isLoggedIn
        ? PageType.notification
        : PageType.fav;
    super.build(context);
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (BuildContext context, AuthState authState) {
        L10n.watch(context);
        return BlocConsumer<NotificationCubit, NotificationState>(
          listenWhen: (NotificationState previous, NotificationState current) =>
              previous.status != current.status,
          listener:
              (BuildContext context, NotificationState notificationState) {
                if (notificationState.status == Status.success) {
                  refreshControllerNotification
                    ..refreshCompleted()
                    ..loadComplete();
                }
              },
          builder: (BuildContext context, NotificationState notificationState) {
            L10n.watch(context);
            final double topPadding =
                context.watch<PreferenceCubit>().state.isHackerNewsThemeEnabled
                ? Dimens.pt64
                : Dimens.pt50;
            return Stack(
              children: <Widget>[
                Positioned.fill(
                  top: topPadding,
                  child: Visibility(
                    visible: pageType == PageType.submitted,
                    child: BlocConsumer<SubmittedCubit, SubmittedState>(
                      listener:
                          (
                            BuildContext context,
                            SubmittedState submittedState,
                          ) {
                            if (submittedState.status == Status.success) {
                              refreshControllerSubmitted
                                ..refreshCompleted()
                                ..loadComplete();
                            }
                          },
                      builder:
                          (
                            BuildContext context,
                            SubmittedState submittedState,
                          ) {
                            L10n.watch(context);
                            if ((!authState.isLoggedIn ||
                                    submittedState.submittedItems.isEmpty) &&
                                submittedState.status != Status.inProgress) {
                              return CenteredMessageView(
                                content:
                                    'Your past comments '
                                            'and stories will show '
                                            'up here.'
                                        .i18n,
                              );
                            }

                            return ItemsListView<Item>(
                              shouldShowWebPreviewOnStoryTile: false,
                              shouldShowMetadataOnStoryTile: false,
                              shouldShowPreviewImage: context
                                  .read<PreferenceCubit>()
                                  .state
                                  .isStoryTilePreviewImageEnabled,
                              shouldShowFavicon: false,
                              shouldShowUrl: false,
                              shouldShowAuthor: false,
                              shouldUseMinimalTileForStory: true,
                              refreshController: refreshControllerSubmitted,
                              items: submittedState.submittedItems
                                  .where((Item e) => !e.dead && !e.deleted)
                                  .toList(),
                              onRefresh: () {
                                HapticFeedbackUtils.light();
                                context.read<SubmittedCubit>().refresh();
                              },
                              onLoadMore: () {
                                context.read<SubmittedCubit>().loadMore();
                              },
                              onTap: (Item item) {
                                if (item is Story) {
                                  goToItemScreen(
                                    args: ItemScreenArgs(item: item),
                                  );
                                } else if (item is Comment) {
                                  onCommentTapped(item);
                                }
                              },
                            );
                          },
                    ),
                  ),
                ),
                Positioned.fill(
                  top: topPadding,
                  child: Visibility(
                    visible: pageType == PageType.fav,
                    child: FavoritesScreen(
                      refreshController: refreshControllerFav,
                      authState: authState,
                      onItemTap: (Item item) =>
                          goToItemScreen(args: ItemScreenArgs(item: item)),
                    ),
                  ),
                ),
                Positioned.fill(
                  top: topPadding,
                  child: Visibility(
                    visible: pageType == PageType.history,
                    child: HistoryView(
                      onItemTap: (Story story) =>
                          goToItemScreen(args: ItemScreenArgs(item: story)),
                    ),
                  ),
                ),
                Positioned.fill(
                  top: topPadding,
                  child: Visibility(
                    visible: pageType == PageType.search,
                    maintainState: true,
                    child: const SearchScreen(),
                  ),
                ),
                Positioned.fill(
                  top: topPadding,
                  child: Visibility(
                    visible: pageType == PageType.notification,
                    child: notificationState.comments.isEmpty
                        ? CenteredMessageView(
                            content:
                                'New replies to your '
                                        'comments or stories will '
                                        'show up here.'
                                    .i18n,
                          )
                        : InboxView(
                            refreshController: refreshControllerNotification,
                            unreadCommentsIds:
                                notificationState.unreadCommentsIds,
                            comments: notificationState.comments,
                            onCommentTapped: (Comment cmt) {
                              onCommentTapped(
                                cmt,
                                then: () {
                                  context.read<NotificationCubit>().markAsRead(
                                    cmt.id,
                                  );
                                },
                              );
                            },
                            onMarkAllAsReadTapped: () {
                              context.read<NotificationCubit>().markAllAsRead();
                            },
                            onLoadMore: () {
                              context.read<NotificationCubit>().loadMore();
                            },
                            onRefresh: () {
                              HapticFeedbackUtils.light();
                              context.read<NotificationCubit>().refresh();
                            },
                          ),
                  ),
                ),
                Visibility(
                  visible: pageType == PageType.settings,
                  child: Positioned.fill(
                    top:
                        context
                            .read<PreferenceCubit>()
                            .state
                            .isHackerNewsThemeEnabled
                        ? Dimens.pt64
                        : Dimens.pt50,
                    child: const SettingsView(),
                  ),
                ),
                Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top:
                          context
                              .read<PreferenceCubit>()
                              .state
                              .isHackerNewsThemeEnabled
                          ? Dimens.pt12
                          : Dimens.zero,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      controller: scrollController,
                      child: Row(
                        children: <Widget>[
                          const SizedBox(width: Dimens.pt12),
                          if (authState.isLoggedIn) ...<Widget>[
                            CustomChip(
                              label: 'Submit'.i18n,
                              selected: false,
                              onSelected: (bool val) {
                                if (authState.isLoggedIn) {
                                  context.push(Paths.item.submit);
                                } else {
                                  showSnackBar(
                                    content:
                                        'You need to log in '
                                                'first.'
                                            .i18n,
                                    label: 'Log in'.i18n,
                                    action: onLoginTapped,
                                  );
                                }
                              },
                            ),
                            const SizedBox(width: Dimens.pt12),
                            CustomChip(
                              label: 'Inbox: {count}'.i18nWith(<String, Object>{
                                'count':
                                    notificationState.unreadCommentsIds.length,
                              }),
                              selected: pageType == PageType.notification,
                              onSelected: (bool val) {
                                if (val) {
                                  setState(() {
                                    pageType = PageType.notification;
                                  });
                                }
                              },
                            ),
                            const SizedBox(width: Dimens.pt12),
                          ],
                          CustomChip(
                            label: 'Favorite'.i18n,
                            selected: pageType == PageType.fav,
                            onSelected: (bool val) {
                              if (val) {
                                setState(() {
                                  pageType = PageType.fav;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: Dimens.pt12),
                          CustomChip(
                            label: 'History'.i18n,
                            selected: pageType == PageType.history,
                            onSelected: (bool val) {
                              if (val) {
                                setState(() {
                                  pageType = PageType.history;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: Dimens.pt12),
                          if (authState.isLoggedIn) ...<Widget>[
                            CustomChip(
                              label: 'Submitted'.i18n,
                              selected: pageType == PageType.submitted,
                              onSelected: (bool val) {
                                if (val) {
                                  setState(() {
                                    pageType = PageType.submitted;
                                  });
                                }
                              },
                            ),
                            const SizedBox(width: Dimens.pt12),
                          ],
                          CustomChip(
                            label: 'Search'.i18n,
                            selected: pageType == PageType.search,
                            onSelected: (bool val) {
                              if (val) {
                                setState(() {
                                  pageType = PageType.search;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: Dimens.pt12),
                          CustomChip(
                            label: 'Settings'.i18n,
                            selected: pageType == PageType.settings,
                            onSelected: (bool val) {
                              if (val) {
                                setState(() {
                                  pageType = PageType.settings;
                                });
                              }
                            },
                          ),
                          const SizedBox(width: Dimens.pt12),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void onCommentTapped(Comment comment, {VoidCallback? then}) {
    throttle.run(() {
      context.read<NotificationCubit>().onCommentTapped(
        comment,
        then: ((Story, List<Comment>)? res) {
          if (res != null && mounted) {
            final Story parent = res.$1;
            final List<Comment> children = res.$2;
            goToItemScreen(
              args: ItemScreenArgs(
                item: parent,
                targetComments: children.isEmpty
                    ? <Comment>[comment]
                    : <Comment>[
                        ...children,
                        comment.copyWith(level: children.length),
                      ],
                shouldOnlyShowTargetComment: true,
              ),
            )?.then((_) => then?.call());
          }
        },
      );
    });
  }

  @override
  bool get wantKeepAlive => true;
}
