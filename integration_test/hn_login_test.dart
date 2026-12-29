import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    show CookieManager, WebUri;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/paths.dart';
import 'package:hacki/screens/hn_login/hn_login_screen.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cancelling HN login preserves the article browser session', (
    WidgetTester tester,
  ) async {
    final WebUri home = WebUri(Constants.hackerNewsHomepageLink);
    final CookieManager browser = CookieManager.instance();
    const String marker = 'hacki-test-session';
    Future<bool> hasMarker() async =>
        (await browser.getCookie(url: home, name: 'user'))?.value == marker;

    // Use an empty test profile. Never replace or print a real session.
    if (await browser.getCookie(url: home, name: 'user') != null) {
      fail('Run this test with a clean in-app browser profile.');
    }
    addTearDown(() async {
      if (await hasMarker()) {
        await browser.deleteCookie(url: home, name: 'user');
      }
    });
    await browser.setCookie(
      url: home,
      name: 'user',
      value: marker,
      isSecure: true,
      isHttpOnly: true,
      maxAge: 120,
    );
    expect(await hasMarker(), isTrue);

    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(path: '/', builder: (_, _) => const Scaffold()),
        GoRoute(
          path: Paths.hnLogin.landing,
          builder: (_, _) => const HnLoginScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final Future<String?> result = HnLoginScreen.open(
      tester.element(find.byType(Scaffold)),
    );
    await tester.pumpAndSettle();
    expect(
      find.byType(
        defaultTargetPlatform == TargetPlatform.iOS ? UiKitView : AndroidView,
      ),
      findsOneWidget,
    );
    expect(await hasMarker(), isTrue);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(await result == null, isTrue);
    expect(await hasMarker(), isTrue);
  });
}
