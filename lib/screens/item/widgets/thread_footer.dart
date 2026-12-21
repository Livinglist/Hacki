import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/cat_gallery/cat_gallery_screen.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart' hide DateUtils;

class ThreadFooter extends StatelessWidget {
  const ThreadFooter({
    required this.tip,
    required this.isEyeCandyEnabled,
    super.key,
  });

  final String tip;
  final bool isEyeCandyEnabled;

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).hintColor;

    Widget message(String text) => Text(
      text,
      style: TextStyle(fontSize: TextDimens.pt10, color: color),
      textScaler: TextScaler.noScaling,
      textAlign: TextAlign.center,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBoxes.pt100,
        if (tip == Constants.catGalleryHint)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () => CatGalleryScreen.open(context),
            child: Padding(
              padding: const EdgeInsets.all(Dimens.pt16),
              child: Text(
                'ฅ^•ﻌ•^ฅ',
                semanticsLabel: tip,
                style: TextStyle(color: color, fontSize: TextDimens.pt20),
              ),
            ),
          )
        else if (isEyeCandyEnabled)
          GestureDetector(
            onTap: () => unawaited(HapticFeedbackUtils.loadAndPlay()),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(Dimens.pt24),
                child: FaIcon(
                  FontAwesomeIcons.heartPulse,
                  applyTextScaling: false,
                  color: color,
                  size: Dimens.pt36,
                ),
              ),
            ),
          )
        else if (DateUtils.isMidnight)
          message('Time for bed'.i18n)
        else if (DateUtils.isTodayAnniversary)
          message(
            'Hacki turns {years} today!'.i18nWith(<String, Object>{
              'years': DateUtils.yearsSinceFirstCommit,
            }),
          )
        else
          Text(Constants.happyFace, style: TextStyle(color: color)),
        SizedBoxes.pt36,
        message(tip),
      ],
    );
  }
}
