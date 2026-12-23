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
  int reloads = 0;
  late _Delegate delegate;

  @override
  Future<void> reload() async {
    reloads++;
  }

  @override
  Future<bool> canGoBack() async => true;

  @override
  Future<bool> canGoForward() async => false;

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    requests.add(params.uri.toString());
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {
    delegate = handler as _Delegate;
  }
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();

  late PageEventCallback pageStarted;
  late PageEventCallback pageFinished;

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {
    pageStarted = onPageStarted;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    pageFinished = onPageFinished;
  }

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

  testWidgets('preloads the article without attaching a view while scrolling', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);
    final _Controller controller = platform.controllers.single;
    expect(controller.requests, <String>[url]);
    expect(find.text('example.com'), findsOneWidget);
    expect(find.byType(WebViewWidget, skipOffstage: false), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Comment 0'), findsNothing);
    expect(find.byType(WebViewWidget, skipOffstage: false), findsNothing);
    expect(controller.requests, <String>[url]);

    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pump();
    expect(controller.reloads, 1);
    expect(find.byType(WebViewWidget, skipOffstage: false), findsNothing);
  });

  testWidgets('the article fades in and out as the sheet moves', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);
    await tester.tap(handle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final Finder fade = find.descendant(
      of: find.byType(ItemScreenWebView),
      matching: find.byType(FadeTransition),
    );
    final Animation<double> opacity = tester
        .widget<FadeTransition>(fade)
        .opacity;
    expect(opacity.value, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(opacity.value, 1);

    await tester.tap(close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(opacity.value, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(opacity.value, 0);
    expect(find.byType(WebViewWidget), findsNothing);
    expect(platform.controllers.single.requests, <String>[url]);
  });

  testWidgets('collapse keeps the same page and platform view offstage', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);
    final _Controller controller = platform.controllers.single;
    await tester.drag(handle, const Offset(0, -360));
    await tester.pumpAndSettle();
    final Element view = tester.element(find.byType(WebViewWidget));

    const String nextUrl = 'https://next.example.com/';
    controller.delegate.pageStarted(nextUrl);
    await tester.pump();
    controller.delegate.pageFinished(nextUrl);
    await tester.pumpAndSettle();
    expect(find.text('next.example.com'), findsOneWidget);

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsNothing);
    expect(view.mounted, isTrue);
    expect(sheet.isVisible, isTrue);
    expect(find.text('next.example.com'), findsOneWidget);

    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(WebViewWidget)), same(view));
    expect(platform.controllers.single, same(controller));
    expect(controller.requests, <String>[url]);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(controller.requests, <String>[url, 'about:blank']);
  });

  testWidgets('closing stops media and revealing preloads the story again', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);
    final _Controller controller = platform.controllers.single;
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(sheet.isVisible, isFalse);
    expect(controller.requests, <String>[url, 'about:blank']);

    sheet.show();
    await tester.pumpAndSettle();
    expect(handle.hitTestable(), findsOneWidget);
    expect(platform.controllers.single, same(controller));
    expect(controller.requests, <String>[url, 'about:blank', url]);
    expect(find.byType(WebViewWidget, skipOffstage: false), findsNothing);

    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsOneWidget);
    expect(controller.requests, <String>[url, 'about:blank', url]);
  });
}
