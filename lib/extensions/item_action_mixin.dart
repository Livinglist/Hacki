import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/auth/auth_bloc.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/screens.dart'
    show ItemScreenArgs, ShareScreenArgs;
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

@optionalTypeArgs
mixin ItemActionMixin<T extends StatefulWidget> on State<T> {
  /// Hacker News only lets users with more karma than this vouch.
  static const int _vouchKarmaThreshold = 30;

  void showSnackBar({
    required String content,
    VoidCallback? action,
    String? label,
    bool? persist,
  }) {
    context.showSnackBar(
      content: content,
      action: action,
      label: label,
      persist: persist,
    );
  }

  void showErrorSnackBar([String? message]) =>
      context.showErrorSnackBar(message);

  Future<void>? goToItemScreen({
    required ItemScreenArgs args,
    bool forceNewScreen = false,
  }) {
    final bool splitViewEnabled = context.read<SplitViewCubit>().state.enabled;

    if (splitViewEnabled && !forceNewScreen) {
      context.read<SplitViewCubit>().updateItemScreenArgs(args);
    } else {
      context.push(Paths.item.landing, extra: args);
    }

    return Future<void>.value();
  }

  /// Handles the menu selection only if the widget that opened the sheet
  /// is still mounted when it closes.
  void onMoreTapped(
    Item item,
    Rect? rect, {
    Item? parent,
    VoidCallback? onSearchInThreadTapped,
    VoidCallback? onReplyTapped,
  }) {
    HapticFeedbackUtils.light();

    if (item.deleted || (item.dead && !_isDeadShown(item))) {
      return;
    }

    final bool isBlocked = context
        .read<BlocklistCubit>()
        .state
        .blocklist
        .contains(item.by);
    showModalBottomSheet<MenuAction>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return SafeArea(
          child: MorePopupMenu(
            item: item,
            isBlocked: isBlocked,
            onLoginTapped: onLoginTapped,
            onSearchInThreadTapped: onSearchInThreadTapped,
            onReplyTapped: onReplyTapped,
            onViewInSeparateThreadTapped: () => goToItemScreen(
              args: ItemScreenArgs(item: item, shouldUseCommentCache: true),
              forceNewScreen: true,
            ),
          ),
        );
      },
    ).then((MenuAction? action) {
      if (mounted && action != null) {
        switch (action) {
          case MenuAction.upvote:
            break;
          case MenuAction.downvote:
            break;
          case MenuAction.fav:
            onFavTapped(item);
          case MenuAction.share:
            onShareTapped(item, rect, parent: parent);
          case MenuAction.flag:
            onFlagTapped(item);
          case MenuAction.vouch:
          case MenuAction.unvouch:
            // Preserve the choice even if a thread update changed the menu.
            onVouchTapped(item, unvouch: action == MenuAction.unvouch);
          case MenuAction.block:
            onBlockTapped(item, isBlocked: isBlocked);
          case MenuAction.cancel:
            break;
        }
      }
    });
  }

  void onFavTapped(Item item) {
    final FavCubit favCubit = context.read<FavCubit>();
    final bool isFav = favCubit.state.favIds.contains(item.id);
    if (isFav) {
      favCubit.removeFav(item.id);
      showSnackBar(content: 'Removed from favorites.'.i18n);
      HapticFeedbackUtils.success();
    } else {
      favCubit.addFav(item.id);
      showSnackBar(content: 'Added to favorites.'.i18n);
      HapticFeedbackUtils.success();
    }
  }

  Future<void> onShareTapped(Item item, Rect? rect, {Item? parent}) async {
    late final String? linkToShare;
    linkToShare = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                onTap: () => context.pop('image'),
                title: Text('Share as image'.i18n),
              ),
              if (item.url.isNotEmpty)
                ListTile(
                  onTap: () => context.pop(item.url),
                  title: Text('Link to article'.i18n),
                ),
              ListTile(
                onTap: () => context.pop(
                  '${Constants.hackerNewsItemLinkPrefix}${item.id}',
                ),
                title: Text('Link to HN'.i18n),
              ),
            ],
          ),
        );
      },
    );

    if (linkToShare == 'image' && mounted) {
      await context.push(
        Paths.share.landing,
        extra: ShareScreenArgs(item: item, parent: parent),
      );
    } else if (linkToShare != null) {
      await SharePlus.instance.share(
        ShareParams(uri: Uri.parse(linkToShare), sharePositionOrigin: rect),
      );
    }
  }

  Future<void> onFlagTapped(Item item) async {
    final AuthBloc auth = context.read<AuthBloc>();
    final AuthState account = auth.state;
    if (!account.isLoggedIn) {
      showSnackBar(
        content: 'You need to log in first.'.i18n,
        persist: false,
        action: onLoginTapped,
        label: 'Log in'.i18n,
      );
      return;
    }

    final bool isStory = item is Story;
    final bool unflag = account.flaggedItemIds.contains(item.id);
    if (!unflag) {
      final bool? confirmed = await _confirmFlag(item);
      if (!mounted ||
          confirmed != true ||
          auth.state.username != account.username) {
        return;
      }
    }

    auth.add(
      AuthFlag(
        item: item,
        unflag: unflag,
        onResult: ({required bool success}) {
          if (!mounted || auth.state.username != account.username) return;
          if (success) {
            showSnackBar(
              content: switch ((isStory, unflag)) {
                (true, false) => 'Story flagged!'.i18n,
                (false, false) => 'Comment flagged!'.i18n,
                (true, true) => 'Story unflagged!'.i18n,
                (false, true) => 'Comment unflagged!'.i18n,
              },
            );
            HapticFeedbackUtils.success();
          } else {
            showErrorSnackBar(
              unflag
                  ? 'Could not confirm flag removal on Hacker News.'.i18n
                  : 'Could not confirm the flag on Hacker News.'.i18n,
            );
            HapticFeedbackUtils.error();
          }
        },
      ),
    );
  }

  Future<bool?> _confirmFlag(Item item) {
    final bool isStory = item is Story;
    return showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            isStory ? 'Flag this story?'.i18n : 'Flag this comment?'.i18n,
          ),
          content: Text(
            isStory
                ? 'Flag this story posted by {author}?'.i18nWith(
                    <String, Object>{'author': item.by},
                  )
                : 'Flag this comment posted by {author}?'.i18nWith(
                    <String, Object>{'author': item.by},
                  ),
            style: const TextStyle(color: Palette.grey),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(false),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () => context.pop(true),
              child: Text('Yes'.i18n),
            ),
          ],
        );
      },
    );
  }

  /// A visible link story can have a title without any body text.
  bool _isDeadShown(Item item) =>
      context.read<PreferenceCubit>().state.isShowDeadEnabled &&
      (item.isDeadWithText || (item is Story && item.title.trim().isNotEmpty));

  /// Checks karma and asks for confirmation before adding a new vouch.
  ///
  /// Set [unvouch] to withdraw a saved vouch without those checks. Only show
  /// the result to the account that initiated the action.
  Future<void> onVouchTapped(Item item, {bool unvouch = false}) async {
    final AuthBloc auth = context.read<AuthBloc>();
    // Keep the original account across the dialog and the server request.
    final AuthState account = auth.state;
    if (!account.isLoggedIn) {
      showSnackBar(
        content: 'You need to log in to vouch.'.i18n,
        persist: false,
        action: onLoginTapped,
        label: 'Log in'.i18n,
      );
      return;
    }

    // A thread refresh can change the menu while the sheet is closing.
    if (account.vouchedItemIds.contains(item.id) != unvouch) return;

    // Withdrawing a vouch should still work if the user's karma has fallen
    // or the profile hasn't finished loading.
    if (!unvouch) {
      if (account.user.karma <= _vouchKarmaThreshold) {
        HapticFeedbackUtils.error();
        showSnackBar(
          content: 'You need more than {karma} karma to vouch.'.i18nWith(
            <String, Object>{'karma': _vouchKarmaThreshold},
          ),
        );
        return;
      }
      final bool? confirmed = await _confirmVouch(item);
      if (!mounted ||
          confirmed != true ||
          auth.state.username != account.username) {
        return;
      }
    }

    auth.add(
      AuthVouch(
        item: item,
        unvouch: unvouch,
        onResult: ({required bool success}) {
          if (!mounted || auth.state.username != account.username) return;
          if (success) {
            showSnackBar(
              content: switch ((unvouch, item is Story)) {
                (true, _) => 'Vouch removed.'.i18n,
                (false, true) => 'Story vouched!'.i18n,
                (false, false) => 'Comment vouched!'.i18n,
              },
            );
            HapticFeedbackUtils.success();
          } else {
            showErrorSnackBar();
            HapticFeedbackUtils.error();
          }
        },
      ),
    );
  }

  /// Asks whether to help restore the story or comment.
  ///
  /// Dismissal without choosing a button returns null.
  Future<bool?> _confirmVouch(Item item) {
    final bool isStory = item is Story;
    return showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            isStory
                ? 'Vouch for this story?'.i18n
                : 'Vouch for this comment?'.i18n,
          ),
          content: Text(
            isStory
                ? 'Vouch for this dead story posted by {author} so that it '
                          'may be restored?'
                      .i18nWith(<String, Object>{'author': item.by})
                : 'Vouch for this dead comment posted by {author} so that it '
                          'may be restored?'
                      .i18nWith(<String, Object>{'author': item.by}),
            style: const TextStyle(color: Palette.grey),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(false),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () => context.pop(true),
              child: Text('Yes'.i18n),
            ),
          ],
        );
      },
    );
  }

  void onBlockTapped(Item item, {required bool isBlocked}) {
    showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            isBlocked ? 'Unblock this user?'.i18n : 'Block this user?'.i18n,
          ),
          content: Text(
            isBlocked
                ? 'Do you want to unblock {author} and display '
                          'comments posted by this user?'
                      .i18nWith(<String, Object>{'author': item.by})
                : 'Do you want to block {author} and hide comments '
                          'posted by this user?'
                      .i18nWith(<String, Object>{'author': item.by}),
            style: const TextStyle(color: Palette.grey),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(false),
              child: Text('Cancel'.i18n),
            ),
            TextButton(
              onPressed: () => context.pop(true),
              child: Text('Yes'.i18n),
            ),
          ],
        );
      },
    ).then((bool? yesTapped) {
      if (!mounted) return;

      if (yesTapped ?? false) {
        if (isBlocked) {
          context.read<BlocklistCubit>().removeFromBlocklist(item.by);
        } else {
          context.read<BlocklistCubit>().addToBlocklist(item.by);
        }

        showSnackBar(
          content: isBlocked ? 'User unblocked!'.i18n : 'User blocked!'.i18n,
        );
        HapticFeedbackUtils.success();
      }
    });
  }

  void onLoginTapped() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return const LoginDialog();
      },
    );
  }
}
