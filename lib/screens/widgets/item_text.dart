import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

    if (translated != null || searchQuery.isNotEmpty) {
      return _LinkRecognizerOwner(
        builder:
            (
              BuildContext context,
              ValueChanged<TapGestureRecognizer> onRecognizerCreated,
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
                onOpen: (LinkableElement link) =>
                    LinkUtils.launch(link.url, context),
                useTextSpansForLinks: true,
                onLinkRecognizerCreated: onRecognizerCreated,
              );
              if (!selectable) {
                return Text.rich(
                  span,
                  textScaler: textScaler,
                  semanticsLabel: span.toPlainText(),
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
                    (
                      BuildContext context,
                      EditableTextState editableTextState,
                    ) => contextMenuBuilder(
                      context,
                      editableTextState,
                      item: item,
                      displayedText: span.toPlainText(),
                      languageCode: languageCode,
                    ),
                semanticsLabel: span.toPlainText(),
              );
            },
      );
    }

    if (selectable && item is Buildable) {
      return SelectableText.rich(
        buildTextSpan(
          (item as Buildable).elements,
          primaryColor: Theme.of(context).colorScheme.primaryContainer,
          style: style,
          linkStyle: linkStyle,
          onOpen: (LinkableElement link) => LinkUtils.launch(link.url, context),
        ),
        scrollPhysics: const NeverScrollableScrollPhysics(),
        selectionColor: Theme.of(
          context,
        ).colorScheme.primaryContainer.withAlpha(180),
        onTap: onTap,
        textScaler: textScaler,
        onSelectionChanged: onSelectionChanged,
        contextMenuBuilder:
            (BuildContext context, EditableTextState editableTextState) =>
                contextMenuBuilder(context, editableTextState, item: item),
        semanticsLabel: item.text,
      );
    } else {
      if (item is Buildable) {
        return InkWell(
          child: Text.rich(
            buildTextSpan(
              (item as Buildable).elements,
              primaryColor: Theme.of(context).colorScheme.primaryContainer,
              style: style,
              linkStyle: linkStyle,
              onOpen: (LinkableElement link) =>
                  LinkUtils.launch(link.url, context),
            ),
            textScaler: textScaler,
            semanticsLabel: item.text,
          ),
        );
      } else if (selectable) {
        return InkWell(
          child: SelectableLinkify(
            text: item.text,
            textScaler: textScaler,
            style: style,
            linkStyle: linkStyle,
            onOpen: (LinkableElement link) =>
                LinkUtils.launch(link.url, context),
            contextMenuBuilder:
                (BuildContext context, EditableTextState editableTextState) =>
                    contextMenuBuilder(context, editableTextState, item: item),
          ),
        );
      } else {
        return InkWell(
          child: Linkify(
            text: item.text,
            textScaler: textScaler,
            style: style,
            linkStyle: linkStyle,
            onOpen: (LinkableElement link) =>
                LinkUtils.launch(link.url, context),
          ),
        );
      }
    }
  }
}

/// Owns link recognizers for the lifetime of translated or highlighted text.
class _LinkRecognizerOwner extends StatefulWidget {
  const _LinkRecognizerOwner({required this.builder});

  final Widget Function(BuildContext, ValueChanged<TapGestureRecognizer>)
  builder;

  @override
  State<_LinkRecognizerOwner> createState() => _LinkRecognizerOwnerState();
}

class _LinkRecognizerOwnerState extends State<_LinkRecognizerOwner> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final TapGestureRecognizer recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    return widget.builder(context, _recognizers.add);
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }
}
