import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:visibility_detector/visibility_detector.dart';

/// Opts a display into its screen's translation mode without changing its item.
class TranslatedText extends StatefulWidget {
  const TranslatedText({
    required this.commentId,
    required this.source,
    required this.child,
    required this.builder,
    super.key,
  });

  final int commentId;
  final String source;
  final Widget child;
  final Widget Function(BuildContext, String) builder;

  @override
  State<TranslatedText> createState() => _TranslatedTextState();
}

class _TranslatedTextState extends State<TranslatedText> {
  bool _visible = false;

  void _request(TranslationCubit cubit) {
    if (!_visible) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visible) {
        unawaited(
          cubit.translate(commentId: widget.commentId, source: widget.source),
        );
      }
    });
    // A delayed visibility notification can arrive between otherwise idle
    // frames. Post-frame callbacks alone do not request a frame.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final TranslationCubit? cubit = context.read<TranslationCubit?>();
    if (cubit == null) return widget.child;
    final TranslationCubit translationCubit = cubit;
    return VisibilityDetector(
      key: ObjectKey(this),
      onVisibilityChanged: (VisibilityInfo info) {
        _visible = info.visibleFraction > 0;
        if (_visible) _request(translationCubit);
      },
      child: BlocBuilder<TranslationCubit, TranslationState>(
        key: ValueKey<(int, String)>((widget.commentId, widget.source)),
        bloc: translationCubit,
        buildWhen: (TranslationState previous, TranslationState current) =>
            previous.enabled != current.enabled ||
            previous.available != current.available ||
            previous.targetLanguage != current.targetLanguage ||
            previous.translationFor(
                  commentId: widget.commentId,
                  source: widget.source,
                ) !=
                current.translationFor(
                  commentId: widget.commentId,
                  source: widget.source,
                ) ||
            previous.hasFailed(
                  commentId: widget.commentId,
                  source: widget.source,
                ) !=
                current.hasFailed(
                  commentId: widget.commentId,
                  source: widget.source,
                ),
        builder: (BuildContext context, TranslationState state) {
          _request(translationCubit);
          final String? text = state.translationFor(
            commentId: widget.commentId,
            source: widget.source,
          );
          return text == null ? widget.child : widget.builder(context, text);
        },
      ),
    );
  }
}
