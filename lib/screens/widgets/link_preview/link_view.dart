import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/screens/widgets/tap_down_wrapper.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/link_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memoize/function_defs.dart';
import 'package:memoize/memoize.dart';

class LinkView extends StatelessWidget {
  LinkView({
    required this.metadata,
    required this.url,
    required this.readableUrl,
    required this.title,
    required this.description,
    required this.onTap,
    required bool shouldShowUrl,
    required this.bodyMaxLines,
    required this.isImageLeftAligned,
    super.key,
    this.image,
    this.bodyTextOverflow,
    this.hasRead = false,
    this.bgColor,
    this.radius = 0,
  }) : shouldShowUrl = shouldShowUrl && url.isNotEmpty;

  final String metadata;
  final String url;
  final String readableUrl;
  final String title;
  final String description;
  final Widget? image;
  final bool shouldShowUrl;
  final bool hasRead;
  final bool isImageLeftAligned;
  final VoidCallback onTap;
  final TextOverflow? bodyTextOverflow;
  final int bodyMaxLines;
  final double radius;
  final Color? bgColor;

  static final Func3<TextScaler, TextStyle?, double, int> _computeMaxLines =
      memo3((TextScaler textScaler, TextStyle? style, double layoutHeight) {
        if (layoutHeight.isInfinite) return 5;
        final Size size = (TextPainter(
          text: TextSpan(text: 'ABCDEFG', style: style),
          maxLines: 1,
          textScaler: textScaler,
          textDirection: TextDirection.ltr,
        )..layout()).size;
        final int maxLines = max(1, (layoutHeight / size.height).floor());

        return maxLines;
      });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double layoutWidth = constraints.biggest.width;
        final double layoutHeight = constraints.biggest.height;

        final TextStyle? style = Theme.of(context).textTheme.bodyMedium;

        final int maxLines = _computeMaxLines(
          MediaQuery.of(context).textScaler,
          style,
          layoutHeight,
        );

        final List<Widget> children = <Widget>[
          if (image != null)
            Padding(
              padding: isImageLeftAligned
                  ? const EdgeInsets.only(right: 8, top: 5, bottom: 5)
                  : const EdgeInsets.only(left: 8, top: 5, bottom: 5),
              child: TapDownWrapper(
                onTap: () {
                  if (url.isNotEmpty) {
                    LinkUtils.launch(
                      url,
                      context,
                      shouldUseHackiForHnLink: false,
                      shouldUseReader: context
                          .read<PreferenceCubit>()
                          .state
                          .isReaderEnabled,
                      isOfflineReading: context
                          .read<StoriesBloc>()
                          .state
                          .isOfflineReading,
                    );
                  } else {
                    onTap();
                  }
                },
                child: Container(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  height: layoutHeight,
                  width: layoutHeight,
                  child: image,
                ),
              ),
            )
          else
            const SizedBox(width: Dimens.zero),
          TapDownWrapper(
            onTap: onTap,
            child: SizedBox(
              height: image != null ? layoutHeight : null,
              width: image != null
                  ? layoutWidth - layoutHeight - 8
                  : layoutWidth,
              child: Text(
                description,
                textAlign: TextAlign.left,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: hasRead ? Theme.of(context).readGrey : null,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: maxLines,
              ),
            ),
          ),
        ];

        return Row(
          children: isImageLeftAligned ? children : children.reversed.toList(),
        );
      },
    );
  }
}
