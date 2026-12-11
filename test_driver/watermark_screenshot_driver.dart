import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  await integrationDriver(
    onScreenshot:
        (String name, List<int> image, [Map<String, Object?>? args]) async {
          final File screenshot = File('artifacts/$name.png');
          await screenshot.parent.create(recursive: true);
          await screenshot.writeAsBytes(image);
          return image.isNotEmpty;
        },
  );
}
