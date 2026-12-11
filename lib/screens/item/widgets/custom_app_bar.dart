import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/screens/widgets/tips/item_screen_tips.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class CustomAppBar extends AppBar {
  CustomAppBar({
    required BuildContext context,
    required Item item,
    required super.backgroundColor,
    required super.foregroundColor,
    required VoidCallback onFontSizeTap,
    required GlobalKey fontSizeIconButtonKey,
    super.key,
    VoidCallback? onBackTap,
    bool splitViewEnabled = false,
    VoidCallback? onZoomTap,
    bool? expanded,
  }) : super(
         leading: onBackTap == null || !Platform.isAndroid
             ? null
             : IconButton(
                 icon: const Icon(Icons.arrow_back),
                 onPressed: onBackTap,
               ),
         elevation: Dimens.zero,
         actions: <Widget>[
           Flexible(
             child: Padding(
               // Reserve the phone's leading/back-button area. Tablet panes
               // provide their own zoom action instead.
               padding: EdgeInsetsDirectional.only(
                 start: splitViewEnabled ? 0 : kToolbarHeight,
               ),
               child: Row(
                 mainAxisSize: MainAxisSize.min,
                 mainAxisAlignment: MainAxisAlignment.end,
                 children: <Widget>[
                   const TranslationIconButton(),
                   Flexible(
                     child: SingleChildScrollView(
                       scrollDirection: Axis.horizontal,
                       child: Row(
                         mainAxisSize: MainAxisSize.min,
                         children: <Widget>[
                           if (splitViewEnabled) ...<Widget>[
                             IconButton(
                               icon: Icon(
                                 expanded ?? false
                                     ? FeatherIcons.minimize2
                                     : FeatherIcons.maximize2,
                                 size: TextDimens.pt20,
                                 color: Theme.of(context).colorScheme.onSurface,
                               ),
                               onPressed: () {
                                 HapticFeedbackUtils.light();
                                 onZoomTap?.call();
                               },
                             ),
                           ],
                           BlocBuilder<TipsCubit, TipsState>(
                             builder: (BuildContext context, TipsState state) {
                               if (state.isTipsCompleted(Tips.itemScreen)) {
                                 return const SizedBox.shrink();
                               }
                               return const ItemScreenTips();
                             },
                           ),
                           const InThreadSearchIconButton(),
                           IconButton(
                             key: fontSizeIconButtonKey,
                             icon: Text(
                               String.fromCharCode(FeatherIcons.type.codePoint),
                               style: TextStyle(
                                 fontWeight: FontWeight.w800,
                                 fontSize: TextDimens.pt18,
                                 fontFamily: FeatherIcons.type.fontFamily,
                                 package: FeatherIcons.type.fontPackage,
                                 color: Theme.of(context).colorScheme.onSurface,
                               ),
                               textScaler: TextScaler.noScaling,
                             ),
                             onPressed: onFontSizeTap,
                           ),
                           PinIconButton(item: item),
                           FavIconButton(storyId: item.id),
                           const SettingsButton(),
                         ],
                       ),
                     ),
                   ),
                 ],
               ),
             ),
           ),
         ],
       );
}
