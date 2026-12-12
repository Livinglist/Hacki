import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';

/// Displays controller-owned translations without requesting translation work.
class TranslatedText extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final TranslationCubit? cubit = context.read<TranslationCubit?>();
    if (cubit == null) return child;
    return BlocBuilder<TranslationCubit, TranslationState>(
      key: ValueKey<(int, String)>((commentId, source)),
      bloc: cubit,
      buildWhen: (TranslationState previous, TranslationState current) =>
          previous.enabled != current.enabled ||
          previous.available != current.available ||
          previous.targetLanguage != current.targetLanguage ||
          previous.translationFor(commentId: commentId, source: source) !=
              current.translationFor(commentId: commentId, source: source) ||
          previous.hasFailed(commentId: commentId, source: source) !=
              current.hasFailed(commentId: commentId, source: source),
      builder: (BuildContext context, TranslationState state) {
        final String? text = state.translationFor(
          commentId: commentId,
          source: source,
        );
        return text == null ? child : builder(context, text);
      },
    );
  }
}
