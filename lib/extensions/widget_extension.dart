import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/custom_linkify/custom_linkify.dart';
import 'package:hacki/services/dialog_proxy.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

extension ContextMenuBuilder on Widget {
  Widget contextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState, {
    required Item item,
    String? displayedText,
  }) {
    final int start = editableTextState.textEditingValue.selection.start;
    final int end = editableTextState.textEditingValue.selection.end;

    final List<ContextMenuButtonItem> items = <ContextMenuButtonItem>[
      ...editableTextState.contextMenuButtonItems,
    ];

    if (start != -1 && end != -1) {
      late final String text;
      if (displayedText != null) {
        text = displayedText;
      } else if (item is Buildable) {
        text = (item as Buildable).elements
            .map((LinkifyElement e) => e.text)
            .reduce((String value, String e) => '$value$e');
      } else {
        text = item.text;
      }

      // Selection offsets belong to the displayed text, which can differ
      // from the canonical comment when translated.
      final int selectionStart = start.clamp(0, text.length);
      final int selectionEnd = end.clamp(selectionStart, text.length);
      final String selectedText = text.substring(selectionStart, selectionEnd);
      items
        ..insert(
          0,
          ContextMenuButtonItem(
            onPressed: () => DialogProxy.showHackerNewsSearchBottomSheet(
              context,
              selectedText,
            ),
            label: 'Search HN'.i18n,
          ),
        )
        ..addAll(<ContextMenuButtonItem>[
          ContextMenuButtonItem(
            onPressed: () => LinkUtils.launch(
              '''${Constants.wikipediaLink}$selectedText''',
              context,
            ),
            label: 'Wikipedia'.i18n,
          ),
          ContextMenuButtonItem(
            onPressed: () => LinkUtils.launch(
              '''${Constants.wiktionaryLink}$selectedText''',
              context,
            ),
            label: 'Wiktionary'.i18n,
          ),
        ]);
    }

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: items,
    );
  }
}

extension WidgetModifier on Widget {
  Widget padded([
    EdgeInsetsGeometry value = const EdgeInsets.all(Dimens.pt12),
  ]) {
    return Padding(padding: value, child: this);
  }
}
