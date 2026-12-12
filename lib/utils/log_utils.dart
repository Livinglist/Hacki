import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/utils/logger/file_output.dart';
import 'package:hacki/utils/logger/simple_log_printer.dart';
import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';

abstract final class LogUtils {
  static LogPrinter get logPrinter =>
      kDebugMode ? prettyPrinter : SimpleLogPrinter();

  static LogPrinter get prettyPrinter =>
      PrettyPrinter(dateTimeFormat: DateTimeFormat.onlyTime);

  static LogOutput logOutput(File outputFile) => MultiOutput(<LogOutput>[
    ConsoleOutput(),
    if (kReleaseMode || kProfileMode)
      CustomFileOutput(file: outputFile, overrideExisting: true),
  ]);

  static Future<File> initLogFile() async {
    final Directory tempDir = await getTemporaryDirectory();
    final File logFile = File('${tempDir.path}/${Constants.logFilename}');
    if (logFile.existsSync()) {
      await logFile.rename('${tempDir.path}/${Constants.previousLogFileName}');
    }
    return logFile;
  }

  static Future<File> exportLogs() async {
    final Directory tempDir = await getTemporaryDirectory();
    final String logPath = '${tempDir.path}/${Constants.logFilename}';
    final String previousLogPath =
        '${tempDir.path}/${Constants.previousLogFileName}';
    final File currentSessionLog = File(logPath);
    final File previousSessionLog = File(previousLogPath);

    final Uint8List fileContent = await currentSessionLog.readAsBytes();
    await previousSessionLog.writeAsString(
      '=============== Current session logs ===============\n',
      mode: FileMode.append,
    );
    return previousSessionLog.writeAsBytes(fileContent, mode: FileMode.append);
  }

  static Future<List<String>> exportLogsAsStrings() async {
    final Directory tempDir = await getTemporaryDirectory();
    final String logPath = '${tempDir.path}/${Constants.logFilename}';
    final String previousLogPath =
        '${tempDir.path}/${Constants.previousLogFileName}';
    final File currentSessionLog = File(logPath);
    final File previousSessionLog = File(previousLogPath);

    Future<List<String>> readSession(File file) async {
      try {
        return await file.readAsLines();
      } on PathNotFoundException {
        // A fresh install has no previous log. Temporary files can also expire.
        return <String>[];
      }
    }

    final List<String> currentLog = await readSession(currentSessionLog);
    final List<String> prevLog = await readSession(previousSessionLog);
    return <String>[
      ...prevLog,
      if (currentLog.isNotEmpty)
        '=============== Current session logs ===============',
      ...currentLog,
    ];
  }
}
