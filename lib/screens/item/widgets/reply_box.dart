import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class ReplyBox extends StatefulWidget {
  const ReplyBox({
    required this.focusNode,
    required this.textEditingController,
    required this.onSendTapped,
    required this.onChanged,
    super.key,
  });

  final FocusNode focusNode;
  final TextEditingController textEditingController;
  final VoidCallback onSendTapped;
  final ValueChanged<String> onChanged;

  @override
  _ReplyBoxState createState() => _ReplyBoxState();
}

class _ReplyBoxState extends State<ReplyBox> with ItemActionMixin {
  bool expanded = false;
  double? expandedHeight;

  static const double collapsedHeight = Dimens.replyBoxCollapsedHeight;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    expandedHeight = MediaQuery.of(context).size.height;
    final bool isSplitViewEnabled = context
        .read<SplitViewCubit>()
        .state
        .enabled;
    return BlocConsumer<EditCubit, EditState>(
      listenWhen: (EditState previous, EditState current) =>
          previous.showReplyBox != current.showReplyBox,
      listener: (BuildContext context, EditState editState) {
        if (editState.showReplyBox) {
          widget.focusNode.requestFocus();
        } else {
          widget.focusNode.unfocus();
        }
      },
      buildWhen: (EditState previous, EditState current) =>
          previous.showReplyBox != current.showReplyBox ||
          previous.itemBeingEdited != current.itemBeingEdited ||
          previous.replyingTo != current.replyingTo,
      builder: (BuildContext context, EditState editState) {
        L10n.watch(context);
        return BlocBuilder<PostCubit, PostState>(
          builder: (BuildContext context, PostState postState) {
            L10n.watch(context);
            final Item? replyingTo = editState.replyingTo;
            final bool isLoading = postState.status.isLoading;
            return Padding(
              padding: EdgeInsets.only(
                bottom: expanded
                    ? Dimens.zero
                    : MediaQuery.of(context).viewInsets.bottom,
              ),
              child: AnimatedContainer(
                height: editState.showReplyBox
                    ? (expanded ? expandedHeight : collapsedHeight)
                    : Dimens.zero,
                duration: AppDurations.ms200,
                decoration: BoxDecoration(
                  boxShadow: <BoxShadow>[
                    if (!isSplitViewEnabled && !Theme.of(context).useMaterial3)
                      BoxShadow(
                        color: expanded ? Palette.transparent : Palette.black26,
                        blurRadius: Dimens.pt40,
                      ),
                  ],
                ),
                child: Material(
                  color: Theme.of(context).useMaterial3
                      ? Palette.transparent
                      : null,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (isSplitViewEnabled)
                        const Divider(height: Dimens.zero),
                      AnimatedContainer(
                        height: expanded
                            ? (isSplitViewEnabled ? Dimens.pt24 : Dimens.pt64)
                            : Dimens.zero,
                        duration: AppDurations.ms300,
                      ),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: Dimens.pt12,
                                top: Dimens.pt8,
                                bottom: Dimens.pt8,
                              ),
                              child: Text(
                                replyingTo == null
                                    ? 'Editing'.i18n
                                    : 'Replying to {author}'.i18nWith(
                                        <String, Object>{
                                          'author': replyingTo.by,
                                        },
                                      ),
                                style: const TextStyle(color: Palette.grey),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (!isLoading) ...<Widget>[
                            ...<Widget>[
                              if (replyingTo != null && replyingTo is Comment)
                                AnimatedOpacity(
                                  opacity: expanded
                                      ? NumSwitch.on
                                      : NumSwitch.off,
                                  duration: AppDurations.ms300,
                                  child: IconButton(
                                    key: Key('quote'.i18n),
                                    icon: Icon(
                                      FeatherIcons.code,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      size: TextDimens.pt18,
                                    ),
                                    onPressed: expanded ? showTextPopup : null,
                                  ),
                                ),
                              IconButton(
                                key: Key('expand'.i18n),
                                icon: Icon(
                                  expanded
                                      ? FeatherIcons.minimize2
                                      : FeatherIcons.maximize2,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: TextDimens.pt18,
                                ),
                                onPressed: () {
                                  setState(() {
                                    expanded = !expanded;
                                  });
                                },
                              ),
                            ],
                            IconButton(
                              key: Key('close'.i18n),
                              icon: Icon(
                                Icons.close,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: () {
                                setState(() {
                                  expanded = false;
                                });

                                final EditState state = context
                                    .read<EditCubit>()
                                    .state;
                                if (state.replyingTo != null &&
                                    state.text.isNotNullOrEmpty) {
                                  showDialog<void>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (BuildContext context) {
                                      L10n.watch(context);
                                      return AlertDialog(
                                        title: Text('Abort editing?'.i18n),
                                        actions: <Widget>[
                                          TextButton(
                                            onPressed: context.pop,
                                            child: Text(
                                              'No'.i18n,
                                              style: const TextStyle(
                                                color: Palette.red,
                                              ),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () {
                                              context.pop();
                                              onCloseTapped();
                                            },
                                            child: Text('Yes'.i18n),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                } else {
                                  onCloseTapped();
                                }
                              },
                            ),
                          ],
                          if (isLoading)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: Dimens.pt12,
                                horizontal: Dimens.pt16,
                              ),
                              child: SizedBox(
                                height: Dimens.pt24,
                                width: Dimens.pt24,
                                child: CircularProgressIndicator(
                                  color: Theme.of(context).colorScheme.primary,
                                  strokeWidth: Dimens.pt2,
                                ),
                              ),
                            )
                          else
                            IconButton(
                              key: Key('send'.i18n),
                              icon: Icon(
                                Icons.send,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: () {
                                widget.onSendTapped();
                                expanded = false;
                              },
                            ),
                        ],
                      ),
                      Expanded(
                        child: TextField(
                          focusNode: widget.focusNode,
                          controller: widget.textEditingController,
                          expands: true,
                          maxLines: null,
                          decoration: const InputDecoration(
                            alignLabelWithHint: true,
                            contentPadding: EdgeInsets.only(left: Dimens.pt10),
                            hintText: '...',
                            hintStyle: TextStyle(color: Palette.grey),
                            enabledBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            border: InputBorder.none,
                          ),
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.newline,
                          onChanged: widget.onChanged,
                        ),
                      ),
                      const SizedBox(height: Dimens.pt8),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void onCloseTapped() {
    context.read<EditCubit>().deleteDraft();
    widget.textEditingController.clear();
  }

  void showTextPopup() {
    final Item? replyingTo = context.read<EditCubit>().state.replyingTo;

    if (replyingTo == null) {
      return;
    } else if (replyingTo is Story) {
      final ItemScreenArgs args = ItemScreenArgs(item: replyingTo);
      context.push(Paths.item.landing, extra: args);
      expanded = false;
      return;
    }

    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        L10n.watch(context);
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: Dimens.pt12,
            vertical: Dimens.pt24,
          ),
          contentPadding: const EdgeInsets.only(bottom: Dimens.pt12),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500, maxHeight: 500),
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(
                    left: Dimens.pt12,
                    top: Dimens.pt6,
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        replyingTo.by,
                        style: const TextStyle(
                          fontSize: TextDimens.pt14,
                          color: Palette.grey,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        child: Text(
                          'View thread'.i18n,
                          style: const TextStyle(fontSize: TextDimens.pt14),
                        ),
                        onPressed: () {
                          HapticFeedbackUtils.light();
                          setState(() {
                            expanded = false;
                          });
                          goToItemScreen(
                            args: ItemScreenArgs(
                              item: replyingTo,
                              shouldUseCommentCache: true,
                            ),
                            forceNewScreen: true,
                          );
                        },
                      ),
                      TextButton(
                        child: Text(
                          'Copy all'.i18n,
                          style: const TextStyle(fontSize: TextDimens.pt14),
                        ),
                        onPressed: () => Clipboard.setData(
                          ClipboardData(text: replyingTo.text),
                        ).then((_) => HapticFeedbackUtils.selection()),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close,
                          color: Theme.of(context).colorScheme.primary,
                          size: TextDimens.pt18,
                        ),
                        onPressed: () => context.pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: Dimens.pt12,
                        right: Dimens.pt6,
                        top: Dimens.pt6,
                      ),
                      child: SingleChildScrollView(
                        child: ItemText(
                          item: replyingTo,
                          selectable: true,
                          textScaler: MediaQuery.of(context).textScaler,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
