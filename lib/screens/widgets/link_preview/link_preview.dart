import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_fadein/flutter_fadein.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/link_preview/image_wrapped_text.dart';
import 'package:hacki/screens/widgets/link_preview/link_view.dart';
import 'package:hacki/screens/widgets/tap_down_wrapper.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class LinkPreview extends StatefulWidget {
  const LinkPreview({
    required this.link,
    required this.story,
    required this.onTap,
    required this.shouldShowMetadata,
    required this.shouldShowUrl,
    required this.isOfflineReading,
    required this.hasRead,
    required this.isExpandedTileEnabled,
    required this.isImageLeftAligned,
    super.key,
    this.cache = const Duration(days: 30),
    this.shouldShowMultimedia = true,
    this.backgroundColor = const Color.fromRGBO(235, 235, 235, 1),
    this.bodyMaxLines = 3,
    this.bodyTextOverflow = TextOverflow.ellipsis,
    this.placeholderWidget,
    this.errorWidget,
    this.errorBody,
    this.errorImage,
    this.errorTitle,
    this.borderRadius,
    this.boxShadow,
    this.removeElevation = false,
  });

  final Story story;
  final VoidCallback onTap;
  final bool hasRead;
  final bool isImageLeftAligned;

  /// Web address (Url that need to be parsed)
  /// For IOS & Web, only HTTP and HTTPS are support
  /// For Android, all urls are supported
  final String link;

  /// Customize background colour
  /// Defaults to `Color.fromRGBO(235, 235, 235, 1)`
  final Color? backgroundColor;

  /// Widget that need to be shown when
  /// plugin is trying to fetch metadata
  /// If not given anything then default one will be shown
  final Widget? placeholderWidget;

  /// Widget that need to be shown if something goes wrong
  /// Defaults to plain container with given background colour
  /// If the issue is know then we will show customized UI
  /// Other options of error params are used
  final Widget? errorWidget;

  /// Title that need to be shown if something goes wrong
  /// Defaults to `Something went wrong!`
  final String? errorTitle;

  /// Body that need to be shown if something goes wrong
  /// Defaults to `Oops! Unable to parse the url.
  /// We have sent feedback to our developers & we will
  /// try to fix this in our next release. Thanks!`
  final String? errorBody;

  /// Image that will be shown if something goes wrong
  /// & when multimedia enabled & no meta data is available
  /// Defaults to `A semi-soccer ball image that looks like crying`
  final String? errorImage;

  /// Give the overflow type for body text (Description)
  /// Defaults to `TextOverflow.ellipsis`
  final TextOverflow bodyTextOverflow;

  /// Give the limit to body text (Description)
  /// Defaults to `3`
  final int bodyMaxLines;

  /// Cache result time, default cache `30 days`
  /// Works only for IOS & not for android
  final Duration cache;

  /// Show or Hide image if available defaults to `true`
  final bool shouldShowMultimedia;

  /// BorderRadius for the card. Defaults to `12`
  final double? borderRadius;

  /// To remove the card elevation set it to `true`
  /// Default value is `false`
  final bool removeElevation;

  /// Box shadow for the card. Defaults to
  /// `[BoxShadow(blurRadius: 3, color: Palette.grey)]`
  final List<BoxShadow>? boxShadow;

  final bool shouldShowMetadata;
  final bool shouldShowUrl;
  final bool isOfflineReading;
  final bool isExpandedTileEnabled;

  @override
  _LinkPreviewState createState() => _LinkPreviewState();
}

class _LinkPreviewState extends State<LinkPreview> {
  InfoBase? _info;
  bool _loading = false;

  @override
  void initState() {
    _loading = true;
    _getInfo();

    super.initState();
  }

  Future<void> _getInfo() async {
    _info = await WebAnalyzer.getInfo(
      story: widget.story,
      cache: widget.cache,
      offlineReading: widget.isOfflineReading,
      multimedia: false,
    );

    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  Widget _buildImage({required String? imageUri, required String? iconUri}) {
    final String url = widget.story.url.trim();
    final String address = url.contains('://') || url.startsWith('//')
        ? url
        : '//$url';
    if (url.isEmpty || Uri.tryParse(address)?.host == 'news.ycombinator.com') {
      return FadeIn(
        child: Image.asset(Constants.hackerNewsLogoPath, fit: BoxFit.fitWidth),
      );
    }

    const Widget error = FadeIn(child: Icon(Icons.public, size: Dimens.pt20));
    if (widget.isExpandedTileEnabled) {
      final String imageUrl = imageUri ?? Constants.favicon(url);
      return Center(
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.scaleDown,
          cacheKey: imageUrl,
          filterQuality: FilterQuality.none,
          errorWidget: (_, __, ___) => error,
        ),
      );
    }

    Widget favicon() => Center(
      child: CachedNetworkImage(
        imageUrl: Constants.favicon(url),
        fit: BoxFit.scaleDown,
        cacheKey: iconUri,
        errorWidget: (_, __, ___) => error,
      ),
    );
    if (imageUri == null || imageUri.isEmpty) return favicon();
    return CachedNetworkImage(
      imageUrl: imageUri,
      fit: BoxFit.scaleDown,
      cacheKey: imageUri,
      errorWidget: (_, __, ___) => favicon(),
    );
  }

  Widget _buildLinkContainer(
    double height, {
    String? title = '',
    String? desc = '',
    String? imageUri = '',
    String? iconUri = '',
  }) {
    final Widget? image = widget.shouldShowMultimedia
        ? _buildImage(imageUri: imageUri, iconUri: iconUri)
        : null;
    if (widget.isExpandedTileEnabled) {
      if (image != null) {
        return ImageWrapText(
          key: ValueKey<int>(widget.story.id),
          text: desc ?? '',
          url: widget.story.url,
          imageHeight: height,
          imageWidth: height,
          hasRead: widget.hasRead,
          isImageLeftAligned: widget.isImageLeftAligned,
          image: image,
          onTap: widget.onTap,
        );
      } else {
        return LayoutBuilder(
          key: ValueKey<int>(widget.story.id),
          builder: (BuildContext context, BoxConstraints constraints) {
            final double availableWidth = constraints.maxWidth;

            return SizedBox(
              width: availableWidth,
              child: TapDownWrapper(
                onTap: widget.onTap,
                child: Text(
                  desc ?? '',
                  maxLines: 20,
                  style: DefaultTextStyle.of(context).style.copyWith(
                    color: widget.hasRead ? Theme.of(context).readGrey : null,
                  ),
                ),
              ),
            );
          },
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        borderRadius: BorderRadius.circular(widget.borderRadius ?? Dimens.pt12),
        boxShadow: widget.removeElevation
            ? <BoxShadow>[]
            : widget.boxShadow ??
                  <BoxShadow>[
                    const BoxShadow(blurRadius: 3, color: Palette.grey),
                  ],
      ),
      height: widget.shouldShowMultimedia ? height : null,
      child: LinkView(
        key: widget.key ?? Key(widget.link),
        metadata: widget.story.simpleMetadata,
        url: widget.link,
        readableUrl: widget.story.readableUrl,
        title: widget.story.title,
        description: desc ?? title ?? 'no comment yet.'.i18n,
        image: image,
        onTap: widget.onTap,
        hasRead: widget.hasRead,
        bodyTextOverflow: widget.bodyTextOverflow,
        bodyMaxLines: widget.bodyMaxLines,
        bgColor: widget.backgroundColor,
        radius: widget.borderRadius ?? 12,
        shouldShowUrl: widget.shouldShowUrl,
        isImageLeftAligned: widget.isImageLeftAligned,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget loadingWidget =
        widget.placeholderWidget ??
        Container(
          height: context.storyTileHeight,
          width: MediaQuery.of(context).size.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              widget.borderRadius ?? Dimens.pt12,
            ),
            color: Palette.grey[200],
          ),
          alignment: Alignment.center,
          child: Text('Fetching data...'.i18n),
        );

    Widget loadedWidget;

    final WebInfo? info = _info as WebInfo?;
    loadedWidget = _info == null
        ? _buildLinkContainer(
            context.storyTileHeight,
            title: widget.errorTitle ?? Constants.errorMessage,
            desc:
                widget.errorBody ??
                'T_T Oops... Unable to parse the URL, '
                        'please try again later.'
                    .i18n,
            imageUri: null,
            iconUri: null,
          )
        : _buildLinkContainer(
            context.storyTileHeight,
            title: widget.errorTitle ?? Constants.errorMessage,
            desc: WebAnalyzer.isNotEmpty(info!.description)
                ? info.description
                : widget.errorBody ??
                      'T_T Oops... Unable to parse the '
                              'URL, please try again later.'
                          .i18n,
            imageUri: info.image,
            iconUri: info.icon,
          );

    return AnimatedCrossFade(
      firstChild: loadingWidget,
      secondChild: loadedWidget,
      crossFadeState: _loading
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      duration: AppDurations.ms500,
    );
  }
}
