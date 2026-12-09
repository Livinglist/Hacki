import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

/// Shared compact trigger for settings menus, with the app's underline style.
class SettingsPopupMenuTrigger extends StatelessWidget {
  const SettingsPopupMenuTrigger({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final InputBorder? enabledBorder = theme.inputDecorationTheme.enabledBorder;
    final BorderSide borderSide = enabledBorder is UnderlineInputBorder
        ? enabledBorder.borderSide
        : BorderSide(color: theme.dividerColor);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.pt4,
        vertical: Dimens.pt12,
      ),
      decoration: BoxDecoration(border: Border(bottom: borderSide)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(child: child),
          Icon(Icons.arrow_drop_down, color: theme.hintColor),
        ],
      ),
    );
  }
}
