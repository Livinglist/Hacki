import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/screens/item/widgets/item_screen_web_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class _WebViewPlatform extends WebViewPlatform {
  final List<_Controller> controllers = <_Controller>[];

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    final _Controller controller = _Controller(params);
    controllers.add(controller);
    return controller;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _WebView(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();

  final List<String> requests = <String>[];

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    requests.add(params.uri.toString());
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {}

  @override
  Future<void> setOnWebResourceError(
    WebResourceErrorCallback onWebResourceError,
  ) async {}
}

class _WebView extends PlatformWebViewWidget {
  _WebView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  const String url = 'https://example.com/article';
  final Finder handle = find.byIcon(Icons.keyboard_arrow_up_rounded);
  final Finder close = find.byIcon(Icons.close_rounded);
  late _WebViewPlatform platform;
  late ItemScreenWebViewController sheet;

  setUp(() {
    platform = _WebViewPlatform();
    WebViewPlatform.instance = platform;
    sheet = ItemScreenWebViewController();
  });

  tearDown(() => sheet.dispose());

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: <Widget>[
            ListView.builder(
              itemExtent: 100,
              itemBuilder: (BuildContext context, int index) =>
                  Text('Comment $index'),
            ),
            ItemScreenWebView(url: url, controller: sheet),
          ],
        ),
      ),
    );
  }

  testWidgets(
    'scrolling comments and hiding the handle never start a web view',
    (WidgetTester tester) async {
      await pumpScreen(tester);
      expect(find.text('example.com'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Comment 0'), findsNothing);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(sheet.isVisible, isFalse);
      sheet.show();
      await tester.pumpAndSettle();
      expect(handle.hitTestable(), findsOneWidget);
      expect(platform.controllers, isEmpty);
      expect(find.byType(WebViewWidget), findsNothing);
    },
  );

  testWidgets('dragging open loads once and collapse preserves the page', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);
    await tester.drag(handle, const Offset(0, -360));
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsOneWidget);
    final _Controller controller = platform.controllers.single;
    expect(controller.requests, <String>[url]);

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsNothing);
    expect(sheet.isVisible, isTrue);

    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsOneWidget);
    expect(platform.controllers.single, same(controller));
    expect(controller.requests, <String>[url]);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(controller.requests, <String>[url, 'about:blank']);
  });

  testWidgets('closing stops media and revealing waits for expansion again', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);
    await tester.tap(handle);
    await tester.pumpAndSettle();
    await tester.tap(handle);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(platform.controllers.single.requests, <String>[url, 'about:blank']);

    sheet.show();
    await tester.pumpAndSettle();
    expect(platform.controllers, hasLength(1));
    expect(find.byType(WebViewWidget), findsNothing);
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(platform.controllers, hasLength(2));
    expect(platform.controllers.last.requests, <String>[url]);
  });
}
