import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hacki/extensions/context_extension.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:hacki/utils/log_utils.dart';
import 'package:material_ui/material_ui.dart';

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  static const String routeName = 'logs';

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  List<String> _logs = <String>[];

  @override
  void initState() {
    super.initState();

    _fetchLogs();
  }

  Future<void> _fetchLogs() async {
    final List<String> logs = await LogUtils.exportLogsAsStrings();
    if (mounted) {
      setState(() {
        _logs = logs;
      });
    }
  }

  Future<void> _copyLogs(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedbackUtils.selection();
    if (mounted) context.showSnackBar(content: 'Logs copied.'.i18n);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: Dimens.zero,
        actions: <Widget>[
          IconButton(
            onPressed: _fetchLogs,
            icon: Icon(
              Icons.refresh,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          IconButton(
            onPressed: _logs.isEmpty ? null : () => _copyLogs(_logs.join('\n')),
            icon: Icon(
              Icons.copy,
              color: _logs.isEmpty
                  ? Palette.grey
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
      body: Scrollbar(
        child: kDebugMode
            ? Column(
                children: <Widget>[
                  SizedBoxes.pt48,
                  Text(
                    "Logs won't show up here in debug "
                            'mode.\nYou can modify '
                            '`LogUtil.logOutput()` to enable it.'
                        .i18n,
                    textAlign: TextAlign.center,
                  ),
                ],
              )
            : ListView(
                reverse: true,
                children: _logs.reversed
                    .map(
                      (String log) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onLongPress: () => _copyLogs(log),
                        child: Text(log),
                      ),
                    )
                    .toList(),
              ),
      ),
    );
  }
}
