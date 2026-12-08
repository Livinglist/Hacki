import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

enum _TextKind { hidden, deleted, dead, blocked, empty }

class CenteredText extends StatelessWidget {
  const CenteredText({required this.text, super.key, this.color = Palette.grey})
    : _kind = null;

  const CenteredText.hidden({Key? key}) : this._(_TextKind.hidden, key: key);

  const CenteredText.deleted({Key? key}) : this._(_TextKind.deleted, key: key);

  const CenteredText.dead({Key? key}) : this._(_TextKind.dead, key: key);

  const CenteredText.blocked({Key? key}) : this._(_TextKind.blocked, key: key);

  const CenteredText.empty({Key? key}) : this._(_TextKind.empty, key: key);

  const CenteredText._(this._kind, {super.key})
    : text = '',
      color = Palette.grey;

  final String text;
  final Color color;
  final _TextKind? _kind;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    final String label = switch (_kind) {
      _TextKind.hidden => 'widgetHidden'.i18n,
      _TextKind.deleted => 'widgetDeleted'.i18n,
      _TextKind.dead => 'widgetDead'.i18n,
      _TextKind.blocked => 'widgetBlocked'.i18n,
      _TextKind.empty => 'widgetEmpty'.i18n,
      null => text,
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Dimens.pt12),
        child: Text(label, style: TextStyle(color: color)),
      ),
    );
  }
}
