import 'package:hacki/config/constants.dart';
import 'package:hacki/screens/widgets/spring_curve.dart';
import 'package:hacki/styles/dimens.dart';
import 'package:hacki/styles/palette.dart';
import 'package:hacki/styles/sized_boxes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class WebViewBottomSheet extends StatefulWidget {
  const WebViewBottomSheet({
    required this.initialUrl,
    required this.isVisible,
    required this.onCloseTapped,
    required this.onDragHandleTapped,
    super.key,
  });

  final String initialUrl;
  final bool isVisible;
  final VoidCallback onCloseTapped;
  final VoidCallback onDragHandleTapped;

  @override
  State<WebViewBottomSheet> createState() => _WebViewBottomSheetState();
}

class _WebViewBottomSheetState extends State<WebViewBottomSheet>
    with SingleTickerProviderStateMixin {
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  late final WebViewController _controller;
  WebViewWidget? _webView;
  String? _currentUrl;
  late final AnimationController _animController;
  late final Animation<double> _rotationAnim;
  late final Animation<double> _webViewOpacity;
  static const double _minChildSize = 0.1;
  static const double _middleChildSize = 0.5;
  static const double _maxChildSize = 0.94;
  bool _isExpanded = false;
  bool _isLoading = false;
  bool _canGoBack = false;
  bool _canGoForward = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (!mounted || !widget.isVisible) return;
            setState(() {
              _isLoading = true;
              _currentUrl = url;
            });
          },
          onPageFinished: (String url) async {
            if (!mounted || !widget.isVisible) return;
            final bool canBack = await _controller.canGoBack();
            final bool canFwd = await _controller.canGoForward();
            if (!mounted || !widget.isVisible) return;
            setState(() {
              _isLoading = false;
              _canGoBack = canBack;
              _canGoForward = canFwd;
              _currentUrl = url;
            });
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted || !_isLoading) return;
            setState(() => _isLoading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.initialUrl));

    _animController = AnimationController(
      duration: AppDurations.ms300,
      vsync: this,
    );
    _rotationAnim = Tween<double>(begin: 0, end: 0.5).animate(_animController);
    // Keep the page fully opaque at both open snap points.
    _webViewOpacity = CurveTween(
      curve: const Interval(
        0,
        (_middleChildSize - _minChildSize) / (_maxChildSize - _minChildSize),
      ),
    ).animate(_animController);
    _sheetController.addListener(_onSheetSizeChanged);
  }

  void _onSheetSizeChanged() {
    final double size = _sheetController.size;
    _animController.value =
        (size - _minChildSize) / (_maxChildSize - _minChildSize);

    final bool expanded = size > _minChildSize;
    if (expanded == _isExpanded) return;

    // Preload through the controller, but only attach a platform view once
    // the reader expands the sheet. Keep its element across later collapses
    // because Android's fullscreen callbacks retain the original context.
    setState(() {
      _isExpanded = expanded;
      _webView ??= WebViewWidget(controller: _controller);
    });
  }

  @override
  void didUpdateWidget(WebViewBottomSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible == widget.isVisible) return;

    if (widget.isVisible) {
      _controller.loadRequest(Uri.parse(widget.initialUrl));
    } else {
      _currentUrl = null;
      _isLoading = false;
      _canGoBack = false;
      _canGoForward = false;
      _stopPlayback();
    }
  }

  void _stopPlayback() {
    // WKWebView can keep playing media after the view is hidden or removed.
    _controller.loadRequest(Uri.parse('about:blank'));
  }

  @override
  void dispose() {
    _stopPlayback();
    _animController.dispose();
    _sheetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      controller: _sheetController,
      snapAnimationDuration: AppDurations.ms200,
      initialChildSize: _minChildSize,
      minChildSize: _minChildSize,
      maxChildSize: _maxChildSize,
      snap: true,
      snapSizes: const <double>[_minChildSize, _middleChildSize, _maxChildSize],
      builder: (BuildContext context, ScrollController scrollController) {
        return Material(
          color: Palette.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(Dimens.pt20),
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Theme.of(
                    context,
                  ).colorScheme.shadow.withValues(alpha: 0.18),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              children: <Widget>[
                GestureDetector(
                  onTap: () {
                    widget.onDragHandleTapped();
                    if (_sheetController.isAttached) {
                      final double animateToSize =
                          _sheetController.size == _minChildSize
                          ? _maxChildSize
                          : _minChildSize;
                      _sheetController.animateTo(
                        animateToSize,
                        duration: AppDurations.ms500,
                        curve: SpringCurve.overDamped,
                      );
                    }
                  },
                  child: SingleChildScrollView(
                    controller: scrollController,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBoxes.pt8,
                        RotationTransition(
                          turns: _rotationAnim,
                          child: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: Theme.of(
                              context,
                            ).colorScheme.onPrimaryContainer,
                          ),
                        ),
                        _UrlBar(
                          url: _currentUrl ?? widget.initialUrl,
                          isLoading: _isLoading,
                          onBack: _canGoBack ? _controller.goBack : null,
                          onForward: _canGoForward
                              ? _controller.goForward
                              : null,
                          onRefresh: _controller.reload,
                          onClose: () {
                            if (_sheetController.isAttached) {
                              if (_sheetController.size == _minChildSize) {
                                widget.onCloseTapped();
                              } else {
                                _sheetController.animateTo(
                                  _minChildSize,
                                  duration: AppDurations.ms300,
                                  curve: Curves.easeOutCubic,
                                );
                              }
                            }
                          },
                        ),
                        SizedBoxes.pt8,
                      ],
                    ),
                  ),
                ),
                if (_webView != null)
                  Expanded(
                    child: Visibility(
                      visible: widget.isVisible && _isExpanded,
                      maintainState: true,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(Dimens.pt20),
                        ),
                        child: FadeTransition(
                          opacity: _webViewOpacity,
                          child: _webView,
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

class _UrlBar extends StatelessWidget {
  const _UrlBar({
    required this.url,
    required this.isLoading,
    required this.onBack,
    required this.onForward,
    required this.onRefresh,
    required this.onClose,
  });

  final String url;
  final bool isLoading;
  final VoidCallback? onBack;
  final VoidCallback? onForward;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.pt8,
        vertical: Dimens.pt4,
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: TextDimens.pt18,
              color: colorScheme.onPrimaryContainer,
            ),
            onPressed: onBack,
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            icon: Icon(
              Icons.arrow_forward_ios_rounded,
              size: TextDimens.pt18,
              color: colorScheme.onPrimaryContainer,
            ),
            onPressed: onForward,
            visualDensity: VisualDensity.compact,
          ),
          SizedBoxes.pt4,
          Expanded(
            child: Container(
              height: Dimens.pt36,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(Dimens.pt10),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: Dimens.pt12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _displayUrl(url),
                      style: TextStyle(
                        fontSize: TextDimens.pt12,
                        color: colorScheme.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBoxes.pt4,
          IconButton(
            icon: Icon(
              isLoading ? Icons.close_rounded : Icons.refresh_rounded,
              size: TextDimens.pt20,
              color: colorScheme.onPrimaryContainer,
            ),
            onPressed: onRefresh,
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: TextDimens.pt20,
              color: colorScheme.onPrimaryContainer,
            ),
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  String _displayUrl(String url) {
    try {
      final Uri uri = Uri.parse(url);
      return uri.host.isNotEmpty ? uri.host : url;
    } catch (_) {
      return url;
    }
  }
}
