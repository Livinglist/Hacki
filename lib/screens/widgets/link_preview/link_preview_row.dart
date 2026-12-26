import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

/// Shared layout for the loading and loaded states of a story preview.
class LinkPreviewRow extends StatelessWidget {
  const LinkPreviewRow({
    required this.image,
    required this.imageWidth,
    required this.imageHeight,
    required this.isImageLeftAligned,
    required this.body,
    super.key,
    this.gap = defaultGap,
  });

  static const double defaultGap = Dimens.pt8;

  final Widget? image;
  final double imageWidth;
  final double imageHeight;
  final bool isImageLeftAligned;
  final Widget body;
  final double gap;

  @override
  Widget build(BuildContext context) {
    // Reserve both vertical insets without pushing wrapped text further down.
    final Widget? preview = image == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: Dimens.pt5),
            child: SizedBox(
              width: imageWidth,
              height: imageHeight - 2 * Dimens.pt5,
              child: image,
            ),
          );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: <Widget>[
        if (preview != null && isImageLeftAligned) preview,
        Expanded(child: body),
        if (preview != null && !isImageLeftAligned) preview,
      ],
    );
  }
}
