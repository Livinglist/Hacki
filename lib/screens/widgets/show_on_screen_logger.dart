import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:hacki/config/locator.dart';
import 'package:logger/logger.dart';

/// Logs every request from a descendant to be scrolled into view, then lets
/// the request through unchanged.
///
/// A focused [EditableText], which a `SelectableText` is built on, asks to
/// have its caret shown whenever it gains focus or its selection changes.
/// The enclosing viewport answers by scrolling, so these requests are one
/// way a tap can move the thread.
///
/// Temporary: added to trace unexpected jumps when collapsing comments.
class ShowOnScreenLogger extends SingleChildRenderObjectWidget {
  const ShowOnScreenLogger({
    required this.label,
    required Widget super.child,
    super.key,
  });

  /// Identifies the widget that made the request in the log.
  final String label;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderShowOnScreenLogger(label);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    (renderObject as _RenderShowOnScreenLogger).label = label;
  }
}

class _RenderShowOnScreenLogger extends RenderProxyBox {
  _RenderShowOnScreenLogger(this.label);

  String label;

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    _log(descendant: descendant, rect: rect, duration: duration);
    super.showOnScreen(
      descendant: descendant,
      rect: rect,
      duration: duration,
      curve: curve,
    );
  }

  void _log({
    required RenderObject? descendant,
    required Rect? rect,
    required Duration duration,
  }) {
    if (!locator.isRegistered<Logger>()) return;
    final StringBuffer message = StringBuffer(
      '[ShowOnScreenLogger] [scroll-debug] showOnScreen from $label '
      'descendant=${descendant?.runtimeType} rect=$rect '
      'duration=${duration.inMilliseconds}ms',
    );
    try {
      final RenderObject target = descendant ?? this;
      final RenderAbstractViewport? viewport = RenderAbstractViewport.maybeOf(
        this,
      );
      if (attached && viewport is RenderViewportBase) {
        final Rect targetRect = rect ?? target.paintBounds;
        final double height = viewport.size.height;
        final double pixels = viewport.offset.pixels;
        // Where the rect really is, measured from the top of the viewport.
        final double actualTop = MatrixUtils.transformRect(
          target.getTransformTo(viewport),
          targetRect,
        ).top;
        // The offsets the viewport would scroll to in order to put the rect
        // at its top and at its bottom. It scrolls when the current offset
        // is not between the two.
        final double leading = viewport
            .getOffsetToReveal(target, 0, rect: targetRect)
            .offset;
        final double trailing = viewport
            .getOffsetToReveal(target, 1, rect: targetRect)
            .offset;
        // Where the viewport believes the rect is. The difference from
        // [actualTop] is the viewport's anchor, in pixels.
        final double assumedTop = leading - pixels;
        final String decision = leading < pixels
            ? 'scroll to leading'
            : trailing > pixels
            ? 'scroll to trailing'
            : 'none';
        message.write(
          ' | viewportHeight=${height.toStringAsFixed(1)} '
          'pixels=${pixels.toStringAsFixed(1)} '
          'actualTop=${actualTop.toStringAsFixed(1)} '
          'assumedTop=${assumedTop.toStringAsFixed(1)} '
          'impliedAnchor='
          '${((actualTop - assumedTop) / height).toStringAsFixed(3)} '
          'revealLeading=${leading.toStringAsFixed(1)} '
          'revealTrailing=${trailing.toStringAsFixed(1)} '
          'expectedScroll=$decision',
        );
      } else {
        message.write(' | viewport=${viewport.runtimeType}');
      }
    } on Object catch (error) {
      // Logging must never get in the way of the request itself.
      message.write(' | could not measure: $error');
    }
    locator.get<Logger>().i(message.toString());
  }
}
