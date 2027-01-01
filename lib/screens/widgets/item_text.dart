import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class ItemText extends StatelessWidget {
  const ItemText({
    required this.item,
    required this.textScaler,
    required this.selectable,
    super.key,
    this.onTap,
    this.translate = false,
    this.searchQuery = '',
  });

  final Item item;

  /// Opt in for the root body and replies in the current thread.
  final bool translate;
  final String searchQuery;
  final TextScaler textScaler;
  final bool selectable;

  /// Reserved for collapsing a comment tile when
  /// [CollapseModePreference] is enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ShowOnScreenLogger(
    label: '${item is Comment ? 'comment' : 'root'} ${item.id}',
    child: _build(context),
  );

  Widget _build(BuildContext context) {
    final Widget original = _buildText(context);
    if (!translate || item.text.isEmpty) return original;
    return TranslatedText(
      commentId: item.id,
      source: item.text,
      child: original,
      builder: (BuildContext context, String translated) => _buildText(
        context,
        translated: translated,
        languageCode:
            context.read<TranslationCubit>().state.targetLanguage ?? 'en',
      ),
    );
  }

  Widget _buildText(
    BuildContext context, {
    String? translated,
    String languageCode = 'en',
  }) {
    final PreferenceState prefState = context.read<PreferenceCubit>().state;
    final TextStyle style = TextStyle(fontSize: prefState.fontSize.fontSize);
    final TextStyle linkStyle = TextStyle(
      fontSize: prefState.fontSize.fontSize,
      decoration: TextDecoration.underline,
      color: Theme.of(context).colorScheme.primary,
    );

    void onSelectionChanged(
      TextSelection selection,
      SelectionChangedCause? cause,
    ) {
      if (cause == SelectionChangedCause.longPress &&
          selection.baseOffset != selection.extentOffset &&
          item is Comment) {
        context.tryRead<CommentsCubit>()?.lock(item as Comment);
      }
    }

    return _LinkRecognizerOwner(
      builder:
          (
            BuildContext context,
            ValueChanged<TapGestureRecognizer> onRecognizerCreated,
            LinkCallback onOpen,
          ) {
            final List<LinkifyElement> elements =
                translated == null && item is Buildable
                ? (item as Buildable).elements
                : LinkifierUtils.linkify(translated ?? item.text);
            final TextSpan span = buildTextSpan(
              searchQuery.isEmpty
                  ? elements
                  : HighlightLinkifier(
                      highlightedText: searchQuery,
                    ).parse(elements, LinkifierUtils.linkifyOptions),
              primaryColor: Theme.of(context).colorScheme.primaryContainer,
              style: style,
              linkStyle: linkStyle,
              onOpen: onOpen,
              // Let long URLs wrap on the same line as a quote or footnote.
              useTextSpansForLinks: true,
              onLinkRecognizerCreated: onRecognizerCreated,
            );
            final String displayedText = span.toPlainText();
            if (!selectable) {
              return Text.rich(
                span,
                textScaler: textScaler,
                semanticsLabel: displayedText,
              );
            }
            return SelectableText.rich(
              span,
              scrollPhysics: const NeverScrollableScrollPhysics(),
              selectionColor: Theme.of(
                context,
              ).colorScheme.primaryContainer.withAlpha(180),
              onTap: onTap,
              textScaler: textScaler,
              onSelectionChanged: onSelectionChanged,
              contextMenuBuilder:
                  (BuildContext context, EditableTextState editableTextState) =>
                      contextMenuBuilder(
                        context,
                        editableTextState,
                        item: item,
                        displayedText: displayedText,
                        languageCode: languageCode,
                      ),
              semanticsLabel: displayedText,
            );
          },
    );
  }
}

/// Keeps tap throttles across rebuilds that replace the link recognizers.
class _LinkRecognizerOwner extends StatefulWidget {
  const _LinkRecognizerOwner({required this.builder});

  final Widget Function(
    BuildContext,
    ValueChanged<TapGestureRecognizer>,
    LinkCallback,
  )
  builder;

  @override
  State<_LinkRecognizerOwner> createState() => _LinkRecognizerOwnerState();
}

class _LinkRecognizerOwnerState extends State<_LinkRecognizerOwner> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  final Map<int, Throttle> _throttles = <int, Throttle>{};
  late final Set<int> _opening = <int>{};

  void _openLink(LinkableElement link) {
    final int? id = link.url.hackerNewsItemId;
    if (id == null) {
      LinkUtils.launch(link.url, context, shouldUseHackiForHnLink: false);
      return;
    }

    // A slow fetch can outlast the throttle window.
    if (_opening.contains(id)) return;
    _throttles
        .putIfAbsent(id, () => Throttle(delay: AppDurations.twoSeconds))
        .run(() async {
          HapticFeedbackUtils.light();
          _opening.add(id);
          try {
            await LinkUtils.openItem(id, context);
          } finally {
            _opening.remove(id);
          }
        });
  }

  void _disposeRecognizers() {
    for (final TapGestureRecognizer recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    return widget.builder(context, _recognizers.add, _openLink);
  }

  @override
  void dispose() {
    for (final Throttle throttle in _throttles.values) {
      throttle.dispose();
    }
    _disposeRecognizers();
    super.dispose();
  }
}
