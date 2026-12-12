import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/link_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:responsive_builder/responsive_builder.dart';

class TimeMachineDialog extends StatelessWidget {
  TimeMachineDialog({
    required this.comment,
    required this.commentsCubit,
    required this.deviceType,
    required this.scrollController,
    super.key,
  }) : rootItem = commentsCubit.state.item;

  final Comment comment;
  final CommentsCubit commentsCubit;
  final Item rootItem;
  final DeviceScreenType deviceType;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TimeMachineCubit>(
      create: (BuildContext context) =>
          TimeMachineCubit()..activateTimeMachine(comment, rootItem),
      child: BlocBuilder<TimeMachineCubit, TimeMachineState>(
        builder: (BuildContext context, TimeMachineState state) {
          final Map<int, Comment> current = <int, Comment>{
            for (final Comment loaded in commentsCubit.state.comments)
              loaded.id: loaded,
            if (rootItem case final Comment root) root.id: root,
          };
          return Material(
            color: Palette.transparent,
            child: Container(
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(Dimens.pt4)),
              ),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const SizedBox(width: Dimens.pt12),
                      Text(
                        'Ancestors:'.i18n,
                        style: TextTheme.of(context).titleMedium,
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close, size: Dimens.pt24),
                        onPressed: () => context.pop(),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      physics: const ClampingScrollPhysics(),
                      children: <Widget>[
                        switch (rootItem) {
                          Story() => StoryTile(
                            shouldShowWebPreview: false,
                            shouldShowPreviewImage: false,
                            shouldShowMetadata: true,
                            shouldShowFavicon: true,
                            shouldShowUrl: true,
                            isExpandedTileEnabled: false,
                            isImageLeftAligned: context
                                .read<PreferenceCubit>()
                                .state
                                .isPreviewImageLeftAligned,
                            story: rootItem as Story,
                            onTap: () {
                              final String url = rootItem.url.isNotEmpty
                                  ? rootItem.url
                                  : '''${Constants.hackerNewsItemLinkPrefix}${rootItem.id}''';
                              LinkUtils.launch(
                                url,
                                context,
                                shouldUseHackiForHnLink: false,
                              );
                            },
                          ),
                          Comment() => Padding(
                            padding: const EdgeInsets.only(right: Dimens.pt4),
                            child: CommentTile(
                              comment: rootItem as Comment,
                              translate: true,
                              isActionable: false,
                              isCollapsable: false,
                              fetchMode: FetchMode.eager,
                            ),
                          ),
                          Item() => const SizedBox.shrink(),
                        },
                        for (final (int i, Comment cmt) in <Comment>[
                          ...state.ancestors.map(
                            (Comment ancestor) =>
                                current[ancestor.id] ?? ancestor,
                          ),
                          current[comment.id] ?? comment,
                        ].indexed) ...<Widget>[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              for (final int _ in 0.to(i, inclusive: false))
                                SizedBoxes.pt6,
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: Dimens.pt6,
                                  left: Dimens.pt6,
                                ),
                                child: Icon(
                                  Icons.subdirectory_arrow_right_rounded,
                                  size: TextDimens.pt18,
                                  color: i == state.ancestors.length
                                      ? Theme.of(context).colorScheme.primary
                                      : null,
                                ),
                              ),
                              Expanded(
                                child: CommentTile(
                                  comment: cmt,
                                  translate: true,
                                  isActionable: false,
                                  isCollapsable: false,
                                  isSelectable: false,
                                  fetchMode: FetchMode.eager,
                                  onTap: () {
                                    context.pop();
                                    // Back returns to the comment that opened
                                    // this dialog.
                                    commentsCubit.scrollToComment(
                                      cmt,
                                      origin: comment,
                                    );
                                  },
                                ),
                              ),
                              SizedBoxes.pt4,
                            ],
                          ),
                          const Divider(height: Dimens.zero),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
