import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/main.dart' as app;
import 'package:hacki/screens/home/home_screen.dart';
import 'package:hacki/screens/home/widgets/widgets.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Map<String, dynamic>> host(
  String path, [
  Map<String, Object?>? payload,
]) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 30);
  try {
    const int port = int.fromEnvironment(
      'DUO_CAPTURE_PORT',
      defaultValue: 8765,
    );
    final Uri url = Uri.http('127.0.0.1:$port', '/$path');
    final HttpClientRequest request = payload == null
        ? await client.getUrl(url)
        : await client.postUrl(url);
    if (payload != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(payload));
    }
    final HttpClientResponse response = await request.close().timeout(
      const Duration(seconds: 360),
    );
    final String body = await utf8.decoder.bind(response).join();
    if (response.statusCode != HttpStatus.ok) {
      throw StateError('Host $path failed with ${response.statusCode}: $body');
    }
    return body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(body) as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('Capture Hacki on a native iOS simulator', (
    WidgetTester tester,
  ) async {
    final FlutterExceptionHandler? previousHandler = FlutterError.onError;
    try {
      // These dismiss one-time prompts without changing window metrics or data.
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (MethodCall call) async => call.method == 'initialize',
      );
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final PackageInfo package = await PackageInfo.fromPlatform();
      await preferences.setStringList('openedVersions', <String>[
        package.version,
      ]);
      await preferences.setBool('tour', true);
      for (final Tips tip in Tips.values) {
        await preferences.setBool('${tip.name}_tips_completed', true);
      }
      await app.main(testing: true);
      final Map<String, dynamic> config = await host('device');
      final String device = config['device'] as String;

      Size window() => tester.view.physicalSize / tester.view.devicePixelRatio;

      Future<bool> waitFor(bool Function() ready, {int seconds = 40}) async {
        final DateTime end = DateTime.now().add(Duration(seconds: seconds));
        while (!ready() && DateTime.now().isBefore(end)) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        return ready();
      }

      final Finder home = find.byType(HomeScreen, skipOffstage: false);
      final Finder stories = find.byWidgetPredicate(
        (Widget widget) =>
            widget is StoryTile && widget.story.id > 0 && !widget.story.isJob,
      );
      final Finder comments = find.byType(CommentTile);
      await tester.pump();
      await waitFor(() => stories.evaluate().isNotEmpty);
      final SplitViewCubit splitView = tester
          .element(home.first)
          .read<SplitViewCubit>();
      final List<String> captured = <String>[];

      Future<void> capture(String name, [String? nextPose]) async {
        // Advance animations while the link previews load and windows resize.
        final int frames = name == 'feed' || name == 'folded' ? 45 : 16;
        for (int i = 0; i < frames; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.pump();
        await tester.pump();
        await host('capture', <String, Object?>{
          'name': name,
          'nextPose': nextPose,
          'logicalWidth': window().width,
          'logicalHeight': window().height,
          'devicePixelRatio': tester.view.devicePixelRatio,
          'physicalWidth': tester.view.physicalSize.width,
          'physicalHeight': tester.view.physicalSize.height,
          'viewPadding': <String, double>{
            'left': tester.view.viewPadding.left,
            'top': tester.view.viewPadding.top,
            'right': tester.view.viewPadding.right,
            'bottom': tester.view.viewPadding.bottom,
          },
          'splitView': splitView.state.enabled,
          'tabletHome': find.byType(TabletHomeScreen).evaluate().isNotEmpty,
          'storyTiles': stories.evaluate().length,
          'commentTiles': comments.evaluate().length,
        });
        captured.add(name);
      }

      Future<void> selectStory() async {
        await tester.pump(const Duration(seconds: 1));
        final Iterable<StoryTile> tiles = tester.widgetList<StoryTile>(stories);
        if (tiles.isEmpty) return;
        final StoryTile fallback = tiles.firstWhere(
          (StoryTile tile) => tile.story.descendants > 0,
          orElse: () => tiles.first,
        );
        final StoryTile story = tiles.firstWhere(
          (StoryTile tile) =>
              tile.story.title.startsWith('Frontier AI arrives in laptop'),
          orElse: () => fallback,
        );
        story.onTap();
        await tester.pump();
        await waitFor(() => comments.evaluate().isNotEmpty);
      }

      switch (device) {
        case 'duo':
          await capture('folded', 'open');
          await waitFor(() => window().shortestSide >= 600, seconds: 20);
          await capture('unfolded-feed');
          await selectStory();
          final Size openSize = window();
          await capture('unfolded', 'rotate');
          await waitFor(() => window() != openSize, seconds: 12);
          await capture('rotated', 'portrait');
          await waitFor(() => window() == openSize, seconds: 12);
          await capture('unfolded-again', 'side');
          await waitFor(
            () => !splitView.state.enabled && window().width < 600,
            seconds: 30,
          );
          await capture('side');
          if (stories.evaluate().isEmpty && !splitView.state.enabled) {
            await tester.binding.handlePopRoute();
            await waitFor(() => stories.evaluate().isNotEmpty, seconds: 12);
            await capture('side-feed');
          }
        case 'ipad':
          await selectStory();
          await capture('portrait', 'rotate');
          await waitFor(() => window().width > window().height, seconds: 12);
          await capture('landscape');
        case 'phone':
          await capture('feed');
          await selectStory();
          await capture('thread');
        default:
          throw ArgumentError.value(device);
      }
      await host('done', <String, Object?>{'captures': captured});
    } on Object catch (error, stack) {
      await host('error', <String, Object?>{
        'error': error.toString(),
        'stack': stack.toString(),
      });
      rethrow;
    } finally {
      FlutterError.onError = previousHandler;
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
