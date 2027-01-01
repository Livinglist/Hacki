import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show Cookie, CookieManager, InAppWebViewController, WebUri;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/config/router.dart' as app;
import 'package:hacki/screens/hn_login/hn_login_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

const String _host = 'news.ycombinator.com';
const String _login = 'https://$_host/login';

class _Cookies extends Fake implements CookieManager {
  final List<Cookie> jar = <Cookie>[];
  bool canDelete = true;

  @override
  Future<List<Cookie>> getCookies({
    required WebUri url,
    InAppWebViewController? iosBelow11WebViewController,
    InAppWebViewController? webViewController,
  }) async {
    expectSync(url.toString(), 'https://$_host/');
    return jar;
  }

  @override
  Future<bool> deleteCookie({
    required WebUri url,
    required String name,
    String path = '/',
    String? domain,
    InAppWebViewController? iosBelow11WebViewController,
    InAppWebViewController? webViewController,
  }) async {
    expectSync(url.toString(), 'https://$_host/');
    if (!canDelete) return false;
    jar.removeWhere(
      (Cookie cookie) =>
          cookie.name == name &&
          cookie.domain == domain &&
          (cookie.path ?? '/') == path,
    );
    return true;
  }
}

class _WebViewPlatform extends WebViewPlatform {
  late _Delegate delegate;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _Controller(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _WebView(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    expectSync(params.uri.toString(), _login);
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
}

class _WebView extends PlatformWebViewWidget {
  _WebView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();

  late NavigationRequestCallback navigate;
  late PageEventCallback finish;

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback callback,
  ) async {
    navigate = callback;
  }

  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async {}

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {
    finish = callback;
  }

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {}
}

void main() {
  late _WebViewPlatform platform;
  late _Cookies cookies;
  late Future<String?> result;
  late Element dialog;

  setUpAll(() {
    locator.registerSingleton<RouteObserver<ModalRoute<dynamic>>>(
      RouteObserver<ModalRoute<dynamic>>(),
    );
  });

  tearDownAll(() async {
    app.router.dispose();
    await locator.reset();
  });

  setUp(() {
    platform = _WebViewPlatform();
    WebViewPlatform.instance = platform;
    cookies = _Cookies();
  });

  Future<void> open(WidgetTester tester, {bool tablet = false}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = tablet ? const Size(820, 1180) : const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final GoRoute home = app.router.configuration.routes
        .whereType<GoRoute>()
        .singleWhere((GoRoute route) => route.path == Paths.home.landing);
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(),
          routes: home.routes,
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    unawaited(
      showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (_) => const SimpleDialog(title: Text('Log in')),
      ),
    );
    await tester.pumpAndSettle();
    dialog = tester.element(find.byType(SimpleDialog));
    result = HnLoginScreen.open(dialog, cookieManager: cookies);
    await tester.pumpAndSettle();
    expect(find.byType(HnLoginScreen), findsOneWidget);
    if (tablet) {
      expect(router.state.uri.path, Paths.home.landing);
      expect(
        find.ancestor(
          of: find.byType(HnLoginScreen),
          matching: find.byType(BottomSheet),
        ),
        findsOneWidget,
      );
    } else {
      expect(router.state.uri.path, Paths.hnLogin.landing);
      expect(find.byType(BottomSheet), findsNothing);
    }
  }

  testWidgets('tablet login returns the session to the original dialog', (
    WidgetTester tester,
  ) async {
    await open(tester, tablet: true);
    cookies.jar.add(Cookie(name: 'user', value: 'alice&session'));
    platform.delegate.finish('https://$_host/news');
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.element(find.byType(SimpleDialog)), same(dialog));
    expect(await result, 'user=alice&session');
    expect(cookies.jar, isEmpty);
  });

  testWidgets('closing the tablet sheet clears cookies and keeps the dialog', (
    WidgetTester tester,
  ) async {
    await open(tester, tablet: true);
    await tester.tap(find.byType(CloseButton));
    await tester.pump();
    cookies.jar.add(Cookie(name: 'user', value: 'alice&session'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.element(find.byType(SimpleDialog)), same(dialog));
    expect(await result, isNull);
    expect(cookies.jar, isEmpty);
  });

  testWidgets('the web view reaches the bottom and keeps the side insets', (
    WidgetTester tester,
  ) async {
    tester.view.padding = const FakeViewPadding(
      left: 12,
      right: 12,
      bottom: 34,
    );
    addTearDown(tester.view.resetPadding);
    await open(tester);

    final Rect screen = tester.getRect(find.byType(Scaffold));
    final Rect webView = tester.getRect(find.byType(WebViewWidget));
    expect(webView.bottom, screen.bottom);
    expect(webView.left, screen.left + 12);
    expect(webView.right, screen.right - 12);
  });

  testWidgets('only returns a fresh HN session after the challenge', (
    WidgetTester tester,
  ) async {
    final Cookie other = Cookie(name: 'theme', value: 'dark');
    final Cookie parent = Cookie(
      name: 'user',
      value: 'parent',
      domain: '.ycombinator.com',
    );
    cookies.jar.addAll(<Cookie>[
      other,
      parent,
      Cookie(name: 'user', value: 'old', domain: _host),
    ]);
    await open(tester);
    expect(cookies.jar, <Cookie>[other, parent]);
    platform.delegate.finish(_login);
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsOneWidget);

    cookies.jar.add(
      Cookie(name: 'user', value: 'alice&session', isHttpOnly: true),
    );
    platform.delegate.finish('https://example.com/');
    await tester.pumpAndSettle();
    expect(find.byType(WebViewWidget), findsOneWidget);

    platform.delegate.finish('https://$_host/news');
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(SimpleDialog)), same(dialog));
    expect(await result, 'user=alice&session');
    expect(cookies.jar, <Cookie>[other, parent]);
  });

  testWidgets('blocks top-level navigation away from HN and clears on cancel', (
    WidgetTester tester,
  ) async {
    await open(tester);
    for (final String url in <String>[
      'http://$_host/',
      'https://$_host:123/',
      'https://$_host.example.com/',
      'https://$_host@example.com/',
      'javascript:void(0)',
    ]) {
      expect(
        await platform.delegate.navigate(
          NavigationRequest(url: url, isMainFrame: true),
        ),
        NavigationDecision.prevent,
      );
    }
    expect(
      await platform.delegate.navigate(
        const NavigationRequest(url: _login, isMainFrame: true),
      ),
      NavigationDecision.navigate,
    );
    cookies.jar.add(Cookie(name: 'user', value: 'alice&session'));
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(SimpleDialog)), same(dialog));
    expect(await result, isNull);
    expect(cookies.jar, isEmpty);
  });

  testWidgets('system back clears cookies received during dismissal', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    // The native web view can finish a request during the closing animation.
    cookies.jar.add(Cookie(name: 'user', value: 'alice&session'));
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(SimpleDialog)), same(dialog));
    expect(await result, isNull);
    expect(cookies.jar, isEmpty);
  });

  testWidgets('refuses to start when a stale session cannot be removed', (
    WidgetTester tester,
  ) async {
    cookies.jar.add(Cookie(name: 'user', value: 'old'));
    cookies.canDelete = false;
    await open(tester);
    expect(find.byType(WebViewWidget), findsNothing);
    expect(find.text('Something went wrong...'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });
}
