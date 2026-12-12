import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/utils/log_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel pathProvider = MethodChannel(
    'plugins.flutter.io/path_provider',
  );
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('hacki-logs-test-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (MethodCall call) async {
          expect(call.method, 'getTemporaryDirectory');
          return directory.path;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    await directory.delete(recursive: true);
  });

  test(
    'first session shows current entries without a previous log file',
    () async {
      await File('${directory.path}/${Constants.logFilename}').writeAsString(
        '[E] Translation model download failed\n[I] Retry requested\n',
      );

      final List<String> logs = await LogUtils.exportLogsAsStrings();

      expect(
        logs,
        containsAllInOrder(<String>[
          '[E] Translation model download failed',
          '[I] Retry requested',
        ]),
      );
      expect(
        File('${directory.path}/${Constants.previousLogFileName}').existsSync(),
        isFalse,
      );
    },
  );

  test('missing current log keeps the previous session readable', () async {
    await File(
      '${directory.path}/${Constants.previousLogFileName}',
    ).writeAsString('[E] Previous session error\n');

    expect(await LogUtils.exportLogsAsStrings(), <String>[
      '[E] Previous session error',
    ]);
  });

  test('no log files produce an empty log view', () async {
    expect(await LogUtils.exportLogsAsStrings(), isEmpty);
  });

  test('previous entries appear before current entries', () async {
    await File(
      '${directory.path}/${Constants.previousLogFileName}',
    ).writeAsString('[E] Previous session error\n');
    await File(
      '${directory.path}/${Constants.logFilename}',
    ).writeAsString('[E] Current session error\n');

    expect(
      await LogUtils.exportLogsAsStrings(),
      containsAllInOrder(<String>[
        '[E] Previous session error',
        '=============== Current session logs ===============',
        '[E] Current session error',
      ]),
    );
  });
}
